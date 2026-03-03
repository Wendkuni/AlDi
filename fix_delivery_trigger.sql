-- =====================================================
-- CORRECTION DU TRIGGER DE LIVRAISON
-- Le trigger doit utiliser les colonnes séparées au lieu du JSONB
-- =====================================================

-- D'abord, vérifier/ajouter les colonnes nécessaires
DO $$
BEGIN
    -- delivery_latitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_latitude') THEN
        ALTER TABLE orders ADD COLUMN delivery_latitude DOUBLE PRECISION;
    END IF;
    
    -- delivery_longitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_longitude') THEN
        ALTER TABLE orders ADD COLUMN delivery_longitude DOUBLE PRECISION;
    END IF;
END $$;

-- ========================================
-- FONCTION TRIGGER CORRIGÉE
-- Utilise delivery_latitude/longitude au lieu de JSONB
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
    -- Seulement pour les commandes avec livraison AlDi
    IF NEW.delivery_mode = 'aldi_delivery' OR NEW.delivery_mode = 'yiika_delivery' THEN
        -- Récupérer les coordonnées de la boutique
        IF NEW.shop_id IS NOT NULL THEN
            SELECT latitude, longitude, address 
            INTO v_shop_lat, v_shop_lon, v_shop_address
            FROM shops WHERE id = NEW.shop_id;
        END IF;
        
        -- Utiliser les colonnes séparées pour les coordonnées de livraison
        -- (au lieu d'essayer d'extraire du JSONB)
        v_delivery_lat := NEW.delivery_latitude;
        v_delivery_lon := NEW.delivery_longitude;
        
        -- L'adresse peut être du texte simple ou du JSONB
        IF NEW.delivery_address IS NOT NULL THEN
            -- Essayer d'extraire comme JSONB, sinon utiliser comme texte
            BEGIN
                v_delivery_address := NEW.delivery_address::jsonb->>'address';
            EXCEPTION WHEN OTHERS THEN
                v_delivery_address := NEW.delivery_address::TEXT;
            END;
        END IF;
        
        -- Calculer la distance si les coordonnées sont disponibles
        IF v_shop_lat IS NOT NULL AND v_delivery_lat IS NOT NULL THEN
            -- Formule simple de distance (en km)
            v_distance := SQRT(
                POW((v_delivery_lat - v_shop_lat) * 111, 2) + 
                POW((v_delivery_lon - v_shop_lon) * 111 * COS(RADIANS(v_shop_lat)), 2)
            );
        ELSE
            v_distance := 0;
        END IF;
        
        -- Utiliser le fee de la commande ou calculer
        v_fee := COALESCE(NEW.delivery_fee, 500);
        
        -- Créer l'assignation (si elle n'existe pas déjà)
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
            GREATEST(15, (v_distance * 3)::INTEGER)
        )
        ON CONFLICT (order_id) DO NOTHING; -- Éviter les doublons
        
        RAISE NOTICE 'Delivery assignment created for order %', NEW.id;
    END IF;
    
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    -- En cas d'erreur, ne pas bloquer la création de commande
    RAISE NOTICE 'Erreur création assignation livraison: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ========================================
-- RECRÉER LE TRIGGER
-- ========================================
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ========================================
-- AJOUTER CONSTRAINT UNIQUE SUR order_id
-- ========================================
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint 
        WHERE conname = 'delivery_assignments_order_id_key'
    ) THEN
        ALTER TABLE delivery_assignments 
        ADD CONSTRAINT delivery_assignments_order_id_key UNIQUE (order_id);
    END IF;
EXCEPTION WHEN OTHERS THEN
    RAISE NOTICE 'Constraint might already exist: %', SQLERRM;
END $$;

-- ========================================
-- VÉRIFICATION
-- ========================================
SELECT 'Trigger corrigé avec succès!' as result;
