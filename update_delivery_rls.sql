-- =====================================================
-- MISE À JOUR DES POLITIQUES RLS POUR LES LIVREURS
-- Exécuter ce script sur Supabase pour permettre
-- aux livreurs de voir les commandes en attente
-- =====================================================

-- 1. Supprimer les anciennes politiques si elles existent
DROP POLICY IF EXISTS "Active delivery persons can view pending assignments" ON delivery_assignments;
DROP POLICY IF EXISTS "Delivery persons can accept pending assignments" ON delivery_assignments;

-- 2. Créer la politique pour voir les livraisons en attente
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

-- 3. Créer la politique pour accepter une livraison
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

-- 4. Mettre à jour le trigger pour utiliser aldi_delivery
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
    v_distance DECIMAL;
BEGIN
    -- Pour les commandes avec livraison AlDi ou YiiKA (ancien nom)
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
        
        -- Calculer la distance si les coordonnées sont disponibles
        IF v_shop_lat IS NOT NULL AND v_delivery_lat IS NOT NULL THEN
            -- Distance approximative en km (formule Haversine simplifiée)
            v_distance := 6371 * acos(
                cos(radians(v_shop_lat)) * cos(radians(v_delivery_lat)) *
                cos(radians(v_delivery_lon) - radians(v_shop_lon)) +
                sin(radians(v_shop_lat)) * sin(radians(v_delivery_lat))
            );
        ELSE
            v_distance := 5; -- Distance par défaut
        END IF;
        
        -- Utiliser le fee de la commande ou calculer
        v_fee := COALESCE(NEW.delivery_fee, 500);
        
        -- Créer l'assignation (seulement si elle n'existe pas déjà)
        INSERT INTO delivery_assignments (
            order_id,
            status,
            pickup_latitude,
            pickup_longitude,
            pickup_address,
            delivery_latitude,
            delivery_longitude,
            delivery_address,
            distance_km,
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
            v_distance,
            v_fee,
            GREATEST(15, (v_distance * 3)::INTEGER)
        WHERE NOT EXISTS (
            SELECT 1 FROM delivery_assignments WHERE order_id = NEW.id
        );
        
        RAISE NOTICE 'Delivery assignment processed for order %', NEW.id;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 5. S'assurer que le trigger existe
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- 6. Corriger la fonction accept_delivery_assignment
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

-- 7. Vérifier les assignations existantes
SELECT 
    da.id,
    da.status,
    da.delivery_person_id,
    o.order_number,
    o.delivery_mode
FROM delivery_assignments da
JOIN orders o ON da.order_id = o.id
ORDER BY da.created_at DESC
LIMIT 10;

-- =====================================================
-- INSTRUCTIONS:
-- 1. Exécutez ce script dans l'éditeur SQL de Supabase
-- 2. Vérifiez que les politiques sont créées
-- 3. Testez en créant une commande avec livraison AlDi
-- 4. Connectez-vous en tant que livreur et vérifiez le dashboard
-- =====================================================
