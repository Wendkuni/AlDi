-- ============================================
-- SCRIPT COMPLET: Système de Livraison AlDi
-- À exécuter sur Supabase (SQL Editor)
-- ============================================

-- 1. Table des profils livreurs
CREATE TABLE IF NOT EXISTS delivery_persons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    
    -- Informations personnelles
    full_name VARCHAR(100) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    photo_url TEXT,
    
    -- Véhicule
    vehicle_type VARCHAR(20) NOT NULL DEFAULT 'moto',
    vehicle_plate VARCHAR(20),
    
    -- Zone de couverture
    primary_zone VARCHAR(100),
    coverage_radius_km DECIMAL(5, 2) DEFAULT 10,
    
    -- Documents
    id_card_url TEXT,
    id_card_verified BOOLEAN DEFAULT FALSE,
    
    -- Statut
    status VARCHAR(20) DEFAULT 'active',
    is_available BOOLEAN DEFAULT FALSE,
    
    -- Position actuelle
    current_latitude DECIMAL(10, 8),
    current_longitude DECIMAL(11, 8),
    last_location_update TIMESTAMPTZ,
    
    -- Stats
    total_deliveries INTEGER DEFAULT 0,
    rating DECIMAL(2, 1) DEFAULT 5.0,
    total_ratings INTEGER DEFAULT 0,
    
    -- Gains
    total_earnings DECIMAL(10, 2) DEFAULT 0,
    pending_earnings DECIMAL(10, 2) DEFAULT 0,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    CONSTRAINT vehicle_type_check CHECK (vehicle_type IN ('moto', 'velo', 'voiture', 'pied')),
    CONSTRAINT dp_status_check CHECK (status IN ('pending', 'active', 'suspended', 'inactive'))
);

-- Index pour delivery_persons
CREATE INDEX IF NOT EXISTS idx_delivery_persons_user ON delivery_persons(user_id);
CREATE INDEX IF NOT EXISTS idx_delivery_persons_status ON delivery_persons(status);
CREATE INDEX IF NOT EXISTS idx_delivery_persons_available ON delivery_persons(is_available) WHERE is_available = TRUE;

-- 2. Colonnes supplémentaires pour la table orders (si pas existantes)
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'orders' AND column_name = 'delivery_mode') THEN
        ALTER TABLE orders ADD COLUMN delivery_mode VARCHAR(20) DEFAULT 'vendor_delivery';
    END IF;
    
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'orders' AND column_name = 'delivery_address') THEN
        ALTER TABLE orders ADD COLUMN delivery_address JSONB;
    END IF;
    
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'orders' AND column_name = 'delivery_fee') THEN
        ALTER TABLE orders ADD COLUMN delivery_fee DECIMAL(10,2);
    END IF;
    
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'orders' AND column_name = 'shop_id') THEN
        ALTER TABLE orders ADD COLUMN shop_id UUID REFERENCES shops(id);
    END IF;
END $$;

-- 3. Table des assignations de livraison
-- IMPORTANT: delivery_person_id peut être NULL (livraison en attente)
CREATE TABLE IF NOT EXISTS delivery_assignments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    delivery_person_id UUID REFERENCES delivery_persons(id), -- NULLABLE pour pending
    
    -- Statuts: pending, assigned, picked_up, in_transit, delivered, cancelled
    status VARCHAR(20) NOT NULL DEFAULT 'pending',
    
    -- Adresses pickup (boutique)
    pickup_address TEXT,
    pickup_latitude DECIMAL(10, 8),
    pickup_longitude DECIMAL(11, 8),
    
    -- Adresses delivery (client)
    delivery_address TEXT,
    delivery_latitude DECIMAL(10, 8),
    delivery_longitude DECIMAL(11, 8),
    
    -- Distance et tarif
    distance_km DECIMAL(5, 2),
    delivery_fee DECIMAL(10, 2) DEFAULT 500,
    delivery_person_share DECIMAL(10, 2),
    platform_share DECIMAL(10, 2),
    estimated_duration_minutes INTEGER DEFAULT 30,
    
    -- Timestamps
    assigned_at TIMESTAMPTZ,
    accepted_at TIMESTAMPTZ,
    picked_up_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    cancelled_at TIMESTAMPTZ,
    
    -- Notes et preuves
    pickup_notes TEXT,
    delivery_notes TEXT,
    cancellation_reason TEXT,
    delivery_photo_url TEXT,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW(),
    
    CONSTRAINT assignment_status_check CHECK (
        status IN ('pending', 'assigned', 'picked_up', 'in_transit', 'delivered', 'cancelled')
    )
);

-- Index pour delivery_assignments
CREATE INDEX IF NOT EXISTS idx_assignments_order ON delivery_assignments(order_id);
CREATE INDEX IF NOT EXISTS idx_assignments_delivery_person ON delivery_assignments(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_assignments_status ON delivery_assignments(status);
CREATE INDEX IF NOT EXISTS idx_assignments_pending ON delivery_assignments(status) WHERE status = 'pending';

-- 4. Table de suivi GPS
CREATE TABLE IF NOT EXISTS delivery_tracking (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    assignment_id UUID NOT NULL REFERENCES delivery_assignments(id) ON DELETE CASCADE,
    
    latitude DECIMAL(10, 8) NOT NULL,
    longitude DECIMAL(11, 8) NOT NULL,
    speed DECIMAL(5, 2),
    heading DECIMAL(5, 2),
    accuracy DECIMAL(6, 2),
    
    recorded_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_tracking_assignment ON delivery_tracking(assignment_id);

-- ============================================
-- POLITIQUES RLS (Row Level Security)
-- ============================================

-- Activer RLS sur les tables
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_tracking ENABLE ROW LEVEL SECURITY;

-- Supprimer les anciennes politiques
DROP POLICY IF EXISTS "Users can view own delivery profile" ON delivery_persons;
DROP POLICY IF EXISTS "Users can insert own delivery profile" ON delivery_persons;
DROP POLICY IF EXISTS "Users can update own delivery profile" ON delivery_persons;
DROP POLICY IF EXISTS "Clients can view their delivery assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Delivery persons can view their assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Active delivery persons can view pending assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Delivery persons can update their assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Delivery persons can accept pending assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Anyone can insert delivery assignments" ON delivery_assignments;

-- delivery_persons policies
CREATE POLICY "Users can view own delivery profile" ON delivery_persons
    FOR SELECT USING (user_id = auth.uid());

CREATE POLICY "Users can insert own delivery profile" ON delivery_persons
    FOR INSERT WITH CHECK (user_id = auth.uid());

CREATE POLICY "Users can update own delivery profile" ON delivery_persons
    FOR UPDATE USING (user_id = auth.uid());

-- delivery_assignments policies
CREATE POLICY "Clients can view their delivery assignments" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders 
            WHERE orders.id = delivery_assignments.order_id 
            AND orders.customer_id = auth.uid()
        )
    );

CREATE POLICY "Delivery persons can view their assignments" ON delivery_assignments
    FOR SELECT USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- IMPORTANT: Livreurs actifs peuvent voir les livraisons en attente
CREATE POLICY "Active delivery persons can view pending assignments" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
        )
    );

CREATE POLICY "Delivery persons can update their assignments" ON delivery_assignments
    FOR UPDATE USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- Livreurs peuvent accepter une livraison pending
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

-- Permettre à tous les utilisateurs connectés de créer des assignments (via checkout)
CREATE POLICY "Anyone can insert delivery assignments" ON delivery_assignments
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================
-- FONCTIONS
-- ============================================

-- Fonction pour accepter une livraison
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
    UPDATE delivery_assignments
    SET status = 'assigned',
        delivery_person_id = v_delivery_person_id,
        accepted_at = NOW(),
        updated_at = NOW()
    WHERE id = p_assignment_id
    AND delivery_person_id IS NULL
    AND status = 'pending';
    
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Mission non trouvée ou déjà assignée';
    END IF;
    
    -- Mettre le livreur comme non disponible
    UPDATE delivery_persons
    SET is_available = FALSE
    WHERE id = v_delivery_person_id;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Fonction pour mettre à jour le statut de livraison
CREATE OR REPLACE FUNCTION update_delivery_status(
    p_assignment_id UUID,
    p_status VARCHAR
)
RETURNS BOOLEAN AS $$
DECLARE
    v_delivery_person_id UUID;
    v_fee DECIMAL;
    v_share DECIMAL;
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
        updated_at = NOW()
    WHERE id = p_assignment_id
    AND delivery_person_id = v_delivery_person_id;
    
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Mission non trouvée';
    END IF;
    
    -- Si livré, mettre à jour les stats et gains
    IF p_status = 'delivered' THEN
        SELECT delivery_fee INTO v_fee FROM delivery_assignments WHERE id = p_assignment_id;
        v_share := v_fee * 0.8; -- 80% pour le livreur
        
        UPDATE delivery_assignments
        SET delivery_person_share = v_share,
            platform_share = v_fee * 0.2
        WHERE id = p_assignment_id;
        
        UPDATE delivery_persons
        SET total_deliveries = total_deliveries + 1,
            total_earnings = total_earnings + v_share,
            is_available = TRUE
        WHERE id = v_delivery_person_id;
        
        -- Mettre à jour le statut de la commande
        UPDATE orders
        SET status = 'delivered'
        WHERE id = (SELECT order_id FROM delivery_assignments WHERE id = p_assignment_id);
    END IF;
    
    RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- TRIGGER pour créer assignation automatiquement
-- ============================================

CREATE OR REPLACE FUNCTION create_delivery_assignment_on_order()
RETURNS TRIGGER AS $$
DECLARE
    v_shop_lat DOUBLE PRECISION;
    v_shop_lon DOUBLE PRECISION;
    v_shop_address TEXT;
    v_delivery_lat DOUBLE PRECISION;
    v_delivery_lon DOUBLE PRECISION;
    v_delivery_address TEXT;
    v_fee DECIMAL;
BEGIN
    -- Pour les commandes avec livraison AlDi
    IF NEW.delivery_mode = 'aldi_delivery' OR NEW.delivery_mode = 'yiika_delivery' THEN
        -- Récupérer les coordonnées de la boutique
        IF NEW.shop_id IS NOT NULL THEN
            SELECT latitude, longitude, address INTO v_shop_lat, v_shop_lon, v_shop_address
            FROM shops WHERE id = NEW.shop_id;
        END IF;
        
        -- Extraire les coordonnées de livraison
        IF NEW.delivery_address IS NOT NULL THEN
            v_delivery_lat := (NEW.delivery_address->>'latitude')::DOUBLE PRECISION;
            v_delivery_lon := (NEW.delivery_address->>'longitude')::DOUBLE PRECISION;
            v_delivery_address := NEW.delivery_address->>'address';
        END IF;
        
        v_fee := COALESCE(NEW.delivery_fee, 500);
        
        -- Créer l'assignation
        INSERT INTO delivery_assignments (
            order_id,
            status,
            pickup_latitude,
            pickup_longitude,
            pickup_address,
            delivery_latitude,
            delivery_longitude,
            delivery_address,
            delivery_fee,
            estimated_duration_minutes
        ) 
        SELECT 
            NEW.id,
            'pending',
            v_shop_lat,
            v_shop_lon,
            v_shop_address,
            v_delivery_lat,
            v_delivery_lon,
            v_delivery_address,
            v_fee,
            30
        WHERE NOT EXISTS (
            SELECT 1 FROM delivery_assignments WHERE order_id = NEW.id
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ============================================
-- Activer Realtime
-- ============================================
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND tablename = 'delivery_assignments'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE delivery_assignments;
    END IF;
    
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND tablename = 'delivery_tracking'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE delivery_tracking;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Realtime setup skipped: %', SQLERRM;
END $$;

-- ============================================
-- VÉRIFICATION
-- ============================================
SELECT 'Tables créées:' as info;
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('delivery_persons', 'delivery_assignments', 'delivery_tracking');

SELECT 'Politiques RLS:' as info;
SELECT policyname, tablename FROM pg_policies 
WHERE tablename IN ('delivery_persons', 'delivery_assignments');

-- ============================================
-- FIN DU SCRIPT
-- Copiez et exécutez ce script dans Supabase SQL Editor
-- ============================================
