-- =====================================================
-- TRIGGER POUR CRÉER UNE ASSIGNATION DE LIVRAISON
-- Exécuter après setup_delivery_system.sql
-- =====================================================

-- ========================================
-- 1. AJOUTER LES COLONNES MANQUANTES À orders
-- ========================================
DO $$
BEGIN
    -- delivery_address (JSONB pour stocker lat, lon, address)
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_address') THEN
        ALTER TABLE orders ADD COLUMN delivery_address JSONB;
    END IF;
    
    -- delivery_fee
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_fee') THEN
        ALTER TABLE orders ADD COLUMN delivery_fee DECIMAL(10,2);
    END IF;
    
    -- shop_id
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'shop_id') THEN
        ALTER TABLE orders ADD COLUMN shop_id UUID REFERENCES shops(id);
    END IF;
    
    -- delivery_mode (si pas présent)
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_mode') THEN
        ALTER TABLE orders ADD COLUMN delivery_mode VARCHAR(20) DEFAULT 'vendor_delivery';
    END IF;
END $$;

-- ========================================
-- 2. FONCTION TRIGGER POUR CRÉER ASSIGNATION
-- ========================================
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
    -- Seulement pour les commandes avec livraison AlDi (ou ancien nom YiiKA)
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
            v_distance := calculate_distance_km(v_shop_lat, v_shop_lon, v_delivery_lat, v_delivery_lon);
        ELSE
            v_distance := 0;
        END IF;
        
        -- Utiliser le fee de la commande ou calculer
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
            distance_km,
            delivery_fee,
            estimated_duration_minutes
        ) VALUES (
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
            GREATEST(15, (v_distance * 3)::INTEGER) -- ~20km/h pour moto
        );
        
        RAISE NOTICE 'Delivery assignment created for order %', NEW.id;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ========================================
-- 3. CRÉER LE TRIGGER
-- ========================================
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ========================================
-- 4. VUE POUR LE DASHBOARD LIVREUR
-- ========================================
CREATE OR REPLACE VIEW delivery_dashboard_stats AS
SELECT 
    dp.id as delivery_person_id,
    dp.user_id,
    dp.full_name,
    dp.rating,
    dp.total_deliveries,
    dp.total_earnings,
    dp.is_available,
    (SELECT COUNT(*) FROM delivery_assignments da 
     WHERE da.delivery_person_id = dp.id 
     AND da.status IN ('assigned', 'picked_up')) as active_deliveries,
    (SELECT COUNT(*) FROM delivery_assignments da 
     WHERE da.delivery_person_id = dp.id 
     AND da.status = 'delivered'
     AND da.delivered_at >= CURRENT_DATE) as today_deliveries,
    (SELECT COALESCE(SUM(da.delivery_person_share), 0) FROM delivery_assignments da 
     WHERE da.delivery_person_id = dp.id 
     AND da.status = 'delivered'
     AND da.delivered_at >= CURRENT_DATE) as today_earnings
FROM delivery_persons dp
WHERE dp.status = 'active';

-- ========================================
-- 5. RÉALTIME POUR LE SUIVI
-- ========================================
-- Activer les publications Realtime pour les tables de livraison
DO $$
BEGIN
    -- Activer realtime pour delivery_tracking
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND tablename = 'delivery_tracking'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE delivery_tracking;
    END IF;
    
    -- Activer realtime pour delivery_assignments
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND tablename = 'delivery_assignments'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE delivery_assignments;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Could not add tables to realtime publication: %', SQLERRM;
END $$;

-- ========================================
-- FIN DU SCRIPT
-- ========================================
COMMENT ON FUNCTION create_delivery_assignment_on_order() IS 
    'Trigger function that automatically creates a delivery assignment when an order with aldi_delivery or yiika_delivery mode is created';
