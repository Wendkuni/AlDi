-- ============================================
-- SCRIPT: Système de Livraison Hybride YiiKA
-- Avec livreurs indépendants + suivi GPS
-- ============================================

-- 1. Ajouter le rôle 'delivery' aux utilisateurs
-- Les rôles possibles: client, vendor, delivery, admin
ALTER TABLE users ADD COLUMN IF NOT EXISTS roles TEXT[] DEFAULT ARRAY['client'];

-- Mettre à jour les utilisateurs existants
UPDATE users SET roles = ARRAY['client'] WHERE roles IS NULL;
UPDATE users SET roles = ARRAY['vendor'] WHERE role = 'vendor' AND NOT ('vendor' = ANY(roles));

-- 2. Table des profils livreurs
CREATE TABLE IF NOT EXISTS delivery_persons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    
    -- Informations personnelles
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    photo_url TEXT,
    
    -- Véhicule
    vehicle_type VARCHAR(20) NOT NULL DEFAULT 'moto', -- moto, velo, voiture, pied
    vehicle_plate VARCHAR(20), -- Plaque d'immatriculation si applicable
    
    -- Zone de couverture
    primary_zone VARCHAR(100), -- Ex: "Ouagadougou Centre"
    coverage_radius_km DECIMAL(5, 2) DEFAULT 10, -- Rayon en km
    
    -- Documents (vérification)
    id_card_url TEXT, -- Photo CNI
    id_card_verified BOOLEAN DEFAULT FALSE,
    
    -- Statut
    status VARCHAR(20) DEFAULT 'pending', -- pending, active, suspended, inactive
    is_available BOOLEAN DEFAULT FALSE, -- Disponible pour livraison
    
    -- Position actuelle (mise à jour en temps réel)
    current_latitude DECIMAL(10, 8),
    current_longitude DECIMAL(11, 8),
    last_location_update TIMESTAMPTZ,
    
    -- Stats
    total_deliveries INTEGER DEFAULT 0,
    rating DECIMAL(2, 1) DEFAULT 5.0,
    total_ratings INTEGER DEFAULT 0,
    
    -- Gains
    total_earnings DECIMAL(10, 2) DEFAULT 0,
    pending_earnings DECIMAL(10, 2) DEFAULT 0, -- Non encore payé
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    CONSTRAINT vehicle_type_check CHECK (vehicle_type IN ('moto', 'velo', 'voiture', 'pied')),
    CONSTRAINT status_check CHECK (status IN ('pending', 'active', 'suspended', 'inactive'))
);

-- Index
CREATE INDEX IF NOT EXISTS idx_delivery_persons_user ON delivery_persons(user_id);
CREATE INDEX IF NOT EXISTS idx_delivery_persons_status ON delivery_persons(status);
CREATE INDEX IF NOT EXISTS idx_delivery_persons_available ON delivery_persons(is_available) WHERE is_available = TRUE;
CREATE INDEX IF NOT EXISTS idx_delivery_persons_location ON delivery_persons(current_latitude, current_longitude);

-- 3. Mettre à jour la table orders pour le système hybride
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_type VARCHAR(20) DEFAULT 'vendor';
-- delivery_type: 'pickup' (retrait), 'vendor' (vendeur livre), 'delivery_person' (livreur YiiKA)

ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_person_id UUID REFERENCES delivery_persons(id);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_fee DECIMAL(10, 2) DEFAULT 0;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS estimated_delivery_time TIMESTAMPTZ;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS actual_delivery_time TIMESTAMPTZ;

-- Contrainte
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_delivery_mode_check;
ALTER TABLE orders ADD CONSTRAINT orders_delivery_type_check 
    CHECK (delivery_type IN ('pickup', 'vendor', 'delivery_person'));

-- 4. Table des missions de livraison
CREATE TABLE IF NOT EXISTS delivery_assignments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    delivery_person_id UUID NOT NULL REFERENCES delivery_persons(id),
    
    -- Statuts: pending, accepted, picked_up, in_transit, delivered, cancelled
    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    
    -- Adresses
    pickup_address TEXT NOT NULL, -- Adresse du vendeur
    pickup_latitude DECIMAL(10, 8),
    pickup_longitude DECIMAL(11, 8),
    
    delivery_address TEXT NOT NULL, -- Adresse du client
    delivery_latitude DECIMAL(10, 8),
    delivery_longitude DECIMAL(11, 8),
    
    -- Distance et tarif
    distance_km DECIMAL(5, 2),
    delivery_fee DECIMAL(10, 2) NOT NULL,
    delivery_person_share DECIMAL(10, 2), -- Part du livreur (80%)
    platform_share DECIMAL(10, 2), -- Part YiiKA (20%)
    
    -- Timestamps
    assigned_at TIMESTAMPTZ DEFAULT NOW(),
    accepted_at TIMESTAMPTZ,
    picked_up_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    
    -- Notes
    pickup_notes TEXT, -- Instructions pour récupérer
    delivery_notes TEXT, -- Instructions de livraison
    cancellation_reason TEXT,
    
    -- Preuve de livraison
    delivery_photo_url TEXT,
    delivery_signature_url TEXT,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    CONSTRAINT assignment_status_check CHECK (
        status IN ('pending', 'accepted', 'picked_up', 'in_transit', 'delivered', 'cancelled')
    )
);

-- Index
CREATE INDEX IF NOT EXISTS idx_assignments_order ON delivery_assignments(order_id);
CREATE INDEX IF NOT EXISTS idx_assignments_delivery_person ON delivery_assignments(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_assignments_status ON delivery_assignments(status);

-- 5. Table de suivi GPS en temps réel
CREATE TABLE IF NOT EXISTS delivery_tracking (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id UUID NOT NULL REFERENCES delivery_assignments(id) ON DELETE CASCADE,
    
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    
    speed DECIMAL(5, 2), -- km/h
    heading DECIMAL(5, 2), -- Direction en degrés
    accuracy DECIMAL(6, 2), -- Précision GPS en mètres
    
    recorded_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index pour les requêtes de tracking
CREATE INDEX IF NOT EXISTS idx_tracking_assignment ON delivery_tracking(assignment_id);
CREATE INDEX IF NOT EXISTS idx_tracking_time ON delivery_tracking(recorded_at DESC);

-- Garder seulement les 100 derniers points par livraison
CREATE OR REPLACE FUNCTION cleanup_old_tracking()
RETURNS TRIGGER AS $$
BEGIN
    DELETE FROM delivery_tracking
    WHERE assignment_id = NEW.assignment_id
    AND id NOT IN (
        SELECT id FROM delivery_tracking
        WHERE assignment_id = NEW.assignment_id
        ORDER BY recorded_at DESC
        LIMIT 100
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_cleanup_tracking ON delivery_tracking;
CREATE TRIGGER trigger_cleanup_tracking
    AFTER INSERT ON delivery_tracking
    FOR EACH ROW
    EXECUTE FUNCTION cleanup_old_tracking();

-- 6. Table des tarifs de livraison par zone
CREATE TABLE IF NOT EXISTS delivery_zones (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(100) NOT NULL, -- Ex: "Ouagadougou Centre"
    city VARCHAR(100) NOT NULL,
    
    -- Tarifs
    base_fee DECIMAL(10, 2) NOT NULL DEFAULT 500, -- Frais de base
    fee_per_km DECIMAL(10, 2) NOT NULL DEFAULT 200, -- Par km supplémentaire
    min_fee DECIMAL(10, 2) NOT NULL DEFAULT 500,
    max_fee DECIMAL(10, 2) NOT NULL DEFAULT 5000,
    
    -- Limites
    max_distance_km DECIMAL(5, 2) DEFAULT 20,
    
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Insérer les zones par défaut pour Burkina Faso
INSERT INTO delivery_zones (name, city, base_fee, fee_per_km, min_fee, max_fee) VALUES
    ('Centre-ville', 'Ouagadougou', 500, 150, 500, 3000),
    ('Périphérie', 'Ouagadougou', 750, 200, 750, 4000),
    ('Centre-ville', 'Bobo-Dioulasso', 500, 150, 500, 3000),
    ('Autres zones', 'Ouagadougou', 1000, 250, 1000, 5000)
ON CONFLICT DO NOTHING;

-- 7. Table des évaluations des livreurs
CREATE TABLE IF NOT EXISTS delivery_ratings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id UUID NOT NULL REFERENCES delivery_assignments(id) ON DELETE CASCADE,
    delivery_person_id UUID NOT NULL REFERENCES delivery_persons(id),
    user_id UUID NOT NULL REFERENCES auth.users(id),
    
    rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
    comment TEXT,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    
    UNIQUE(assignment_id, user_id)
);

-- Fonction pour mettre à jour la note moyenne du livreur
CREATE OR REPLACE FUNCTION update_delivery_person_rating()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE delivery_persons
    SET rating = (
        SELECT ROUND(AVG(rating)::NUMERIC, 1)
        FROM delivery_ratings
        WHERE delivery_person_id = NEW.delivery_person_id
    ),
    total_ratings = (
        SELECT COUNT(*)
        FROM delivery_ratings
        WHERE delivery_person_id = NEW.delivery_person_id
    )
    WHERE id = NEW.delivery_person_id;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_update_rating ON delivery_ratings;
CREATE TRIGGER trigger_update_rating
    AFTER INSERT ON delivery_ratings
    FOR EACH ROW
    EXECUTE FUNCTION update_delivery_person_rating();

-- 8. RLS Policies

-- delivery_persons
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view active delivery persons" ON delivery_persons
    FOR SELECT USING (status = 'active' OR user_id = auth.uid());

CREATE POLICY "Users can update own delivery profile" ON delivery_persons
    FOR UPDATE USING (user_id = auth.uid());

CREATE POLICY "Users can insert own delivery profile" ON delivery_persons
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- delivery_assignments
ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Clients can view their delivery assignments" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders 
            WHERE orders.id = delivery_assignments.order_id 
            AND orders.user_id = auth.uid()
        )
    );

CREATE POLICY "Delivery persons can view their assignments" ON delivery_assignments
    FOR SELECT USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- IMPORTANT: Permettre aux livreurs actifs de voir les livraisons en attente (non assignées)
CREATE POLICY "Active delivery persons can view pending assignments" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
            AND is_available = true
        )
    );

CREATE POLICY "Delivery persons can update their assignments" ON delivery_assignments
    FOR UPDATE USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- Permettre aux livreurs d'accepter une livraison (UPDATE pour s'assigner)
CREATE POLICY "Delivery persons can accept pending assignments" ON delivery_assignments
    FOR UPDATE USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
        )
    );

-- delivery_tracking
ALTER TABLE delivery_tracking ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view tracking for their orders" ON delivery_tracking
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM delivery_assignments da
            JOIN orders o ON da.order_id = o.id
            WHERE da.id = delivery_tracking.assignment_id
            AND (o.user_id = auth.uid() OR da.delivery_person_id IN (
                SELECT id FROM delivery_persons WHERE user_id = auth.uid()
            ))
        )
    );

CREATE POLICY "Delivery persons can insert tracking" ON delivery_tracking
    FOR INSERT WITH CHECK (
        EXISTS (
            SELECT 1 FROM delivery_assignments da
            WHERE da.id = delivery_tracking.assignment_id
            AND da.delivery_person_id IN (
                SELECT id FROM delivery_persons WHERE user_id = auth.uid()
            )
        )
    );

-- 9. Fonction pour calculer les frais de livraison
CREATE OR REPLACE FUNCTION calculate_delivery_fee(
    p_pickup_lat DECIMAL,
    p_pickup_lng DECIMAL,
    p_delivery_lat DECIMAL,
    p_delivery_lng DECIMAL,
    p_city VARCHAR DEFAULT 'Ouagadougou'
)
RETURNS DECIMAL AS $$
DECLARE
    v_distance_km DECIMAL;
    v_zone delivery_zones%ROWTYPE;
    v_fee DECIMAL;
BEGIN
    -- Calculer la distance (formule Haversine simplifiée)
    v_distance_km := 111.111 * SQRT(
        POWER(p_delivery_lat - p_pickup_lat, 2) + 
        POWER((p_delivery_lng - p_pickup_lng) * COS(RADIANS(p_pickup_lat)), 2)
    );
    
    -- Trouver la zone
    SELECT * INTO v_zone
    FROM delivery_zones
    WHERE city = p_city AND is_active = TRUE
    ORDER BY base_fee
    LIMIT 1;
    
    IF v_zone IS NULL THEN
        -- Zone par défaut
        v_fee := 500 + (v_distance_km * 200);
    ELSE
        v_fee := v_zone.base_fee + (v_distance_km * v_zone.fee_per_km);
        v_fee := GREATEST(v_zone.min_fee, LEAST(v_fee, v_zone.max_fee));
    END IF;
    
    -- Arrondir à 50 FCFA près
    RETURN ROUND(v_fee / 50) * 50;
END;
$$ LANGUAGE plpgsql;

-- 10. Fonction pour trouver les livreurs disponibles
CREATE OR REPLACE FUNCTION find_available_delivery_persons(
    p_latitude DECIMAL,
    p_longitude DECIMAL,
    p_radius_km DECIMAL DEFAULT 5
)
RETURNS TABLE (
    id UUID,
    full_name VARCHAR,
    phone VARCHAR,
    photo_url TEXT,
    vehicle_type VARCHAR,
    rating DECIMAL,
    total_deliveries INTEGER,
    distance_km DECIMAL
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        dp.id,
        dp.full_name,
        dp.phone,
        dp.photo_url,
        dp.vehicle_type,
        dp.rating,
        dp.total_deliveries,
        (111.111 * SQRT(
            POWER(dp.current_latitude - p_latitude, 2) + 
            POWER((dp.current_longitude - p_longitude) * COS(RADIANS(p_latitude)), 2)
        ))::DECIMAL(5,2) as distance_km
    FROM delivery_persons dp
    WHERE dp.status = 'active'
    AND dp.is_available = TRUE
    AND dp.current_latitude IS NOT NULL
    AND (111.111 * SQRT(
        POWER(dp.current_latitude - p_latitude, 2) + 
        POWER((dp.current_longitude - p_longitude) * COS(RADIANS(p_latitude)), 2)
    )) <= p_radius_km
    ORDER BY distance_km, rating DESC
    LIMIT 10;
END;
$$ LANGUAGE plpgsql;

-- 11. Fonction pour le livreur accepter une mission
CREATE OR REPLACE FUNCTION accept_delivery_assignment(p_assignment_id UUID)
RETURNS BOOLEAN AS $$
DECLARE
    v_delivery_person_id UUID;
BEGIN
    -- Vérifier que le livreur existe et est actif
    SELECT id INTO v_delivery_person_id
    FROM delivery_persons
    WHERE user_id = auth.uid() AND status = 'active';
    
    IF v_delivery_person_id IS NULL THEN
        RAISE EXCEPTION 'Profil livreur non trouvé ou inactif';
    END IF;
    
    -- Assigner le livreur et mettre à jour le statut
    -- La livraison doit être en pending et non assignée
    UPDATE delivery_assignments
    SET status = 'assigned',
        delivery_person_id = v_delivery_person_id,
        accepted_at = NOW(),
        updated_at = NOW()
    WHERE id = p_assignment_id
    AND delivery_person_id IS NULL
    AND status = 'pending';
    
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Mission non trouvée, déjà acceptée ou assignée à un autre livreur';
    END IF;
    
    -- Mettre le livreur comme non disponible
    UPDATE delivery_persons
    SET is_available = FALSE
    WHERE id = v_delivery_person_id;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 12. Fonction pour mettre à jour le statut de livraison
CREATE OR REPLACE FUNCTION update_delivery_status(
    p_assignment_id UUID,
    p_status VARCHAR,
    p_photo_url TEXT DEFAULT NULL
)
RETURNS BOOLEAN AS $$
DECLARE
    v_delivery_person_id UUID;
    v_order_id UUID;
BEGIN
    -- Vérifier le livreur
    SELECT id INTO v_delivery_person_id
    FROM delivery_persons
    WHERE user_id = auth.uid();
    
    IF v_delivery_person_id IS NULL THEN
        RAISE EXCEPTION 'Profil livreur non trouvé';
    END IF;
    
    -- Mettre à jour l'assignment
    UPDATE delivery_assignments
    SET status = p_status,
        picked_up_at = CASE WHEN p_status = 'picked_up' THEN NOW() ELSE picked_up_at END,
        delivered_at = CASE WHEN p_status = 'delivered' THEN NOW() ELSE delivered_at END,
        delivery_photo_url = COALESCE(p_photo_url, delivery_photo_url),
        updated_at = NOW()
    WHERE id = p_assignment_id
    AND delivery_person_id = v_delivery_person_id
    RETURNING order_id INTO v_order_id;
    
    IF v_order_id IS NULL THEN
        RAISE EXCEPTION 'Mission non trouvée';
    END IF;
    
    -- Mettre à jour la commande selon le statut
    IF p_status = 'picked_up' THEN
        UPDATE orders SET status = 'shipped', shipped_at = NOW() WHERE id = v_order_id;
    ELSIF p_status = 'delivered' THEN
        UPDATE orders SET status = 'delivered', delivered_at = NOW() WHERE id = v_order_id;
        -- Libérer le livreur
        UPDATE delivery_persons SET is_available = TRUE WHERE id = v_delivery_person_id;
        -- Incrémenter le compteur
        UPDATE delivery_persons 
        SET total_deliveries = total_deliveries + 1 
        WHERE id = v_delivery_person_id;
    END IF;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 13. Vue pour le tableau de bord livreur
CREATE OR REPLACE VIEW delivery_person_dashboard AS
SELECT 
    dp.id,
    dp.user_id,
    dp.full_name,
    dp.status,
    dp.is_available,
    dp.rating,
    dp.total_deliveries,
    dp.total_earnings,
    dp.pending_earnings,
    (SELECT COUNT(*) FROM delivery_assignments da 
     WHERE da.delivery_person_id = dp.id AND da.status = 'pending') as pending_assignments,
    (SELECT COUNT(*) FROM delivery_assignments da 
     WHERE da.delivery_person_id = dp.id AND da.status IN ('accepted', 'picked_up', 'in_transit')) as active_deliveries
FROM delivery_persons dp;

-- ============================================
-- COMMENTAIRES
-- ============================================
COMMENT ON TABLE delivery_persons IS 'Profils des livreurs indépendants YiiKA';
COMMENT ON TABLE delivery_assignments IS 'Missions de livraison assignées aux livreurs';
COMMENT ON TABLE delivery_tracking IS 'Suivi GPS en temps réel des livraisons';
COMMENT ON TABLE delivery_zones IS 'Zones et tarifs de livraison';
COMMENT ON TABLE delivery_ratings IS 'Évaluations des livreurs par les clients';
