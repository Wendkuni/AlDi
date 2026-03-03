-- ============================================
-- FIX: Livraisons visibles UNIQUEMENT pour les commandes ALDI
-- Le livreur ne doit voir que les commandes où le client a choisi
-- explicitement la livraison par un livreur AlDi (delivery_mode = 'aldi_delivery')
-- ============================================

-- ============================================
-- 1. CORRIGER LE TRIGGER - Ne créer des assignments QUE pour aldi_delivery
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
    v_distance DECIMAL;
BEGIN
    -- IMPORTANT: Créer un assignment UNIQUEMENT pour les commandes 
    -- où le client a choisi la livraison par un livreur AlDi
    -- Les autres modes (vendor_delivery, pickup, etc.) ne créent PAS d'assignment
    
    IF NEW.delivery_mode = 'aldi_delivery' OR NEW.delivery_mode = 'yiika_delivery' THEN
        -- Récupérer les coordonnées de la boutique
        IF NEW.shop_id IS NOT NULL THEN
            SELECT latitude, longitude, address 
            INTO v_shop_lat, v_shop_lon, v_shop_address
            FROM shops WHERE id = NEW.shop_id;
        END IF;
        
        -- Extraire les coordonnées de livraison depuis delivery_address (JSONB ou TEXT)
        BEGIN
            IF NEW.delivery_address IS NOT NULL THEN
                -- Essayer de parser comme JSONB
                IF jsonb_typeof(NEW.delivery_address::jsonb) IS NOT NULL THEN
                    v_delivery_lat := (NEW.delivery_address::jsonb->>'latitude')::DOUBLE PRECISION;
                    v_delivery_lon := (NEW.delivery_address::jsonb->>'longitude')::DOUBLE PRECISION;
                    v_delivery_address := NEW.delivery_address::jsonb->>'address';
                ELSE
                    -- Si ce n'est pas du JSON, utiliser comme texte
                    v_delivery_address := NEW.delivery_address::TEXT;
                END IF;
            END IF;
        EXCEPTION WHEN OTHERS THEN
            -- En cas d'erreur de parsing, utiliser comme texte
            v_delivery_address := NEW.delivery_address::TEXT;
        END;
        
        -- Utiliser les colonnes directes si disponibles
        IF NEW.delivery_latitude IS NOT NULL THEN
            v_delivery_lat := NEW.delivery_latitude;
        END IF;
        IF NEW.delivery_longitude IS NOT NULL THEN
            v_delivery_lon := NEW.delivery_longitude;
        END IF;
        
        -- Calculer la distance si les coordonnées sont disponibles
        IF v_shop_lat IS NOT NULL AND v_delivery_lat IS NOT NULL THEN
            -- Formule Haversine simplifiée
            v_distance := 111.111 * SQRT(
                POWER(v_delivery_lat - v_shop_lat, 2) + 
                POWER((v_delivery_lon - v_shop_lon) * COS(RADIANS(v_shop_lat)), 2)
            );
        ELSE
            v_distance := 0;
        END IF;
        
        -- Utiliser le fee de la commande ou défaut
        v_fee := COALESCE(NEW.delivery_fee, 500);
        
        -- Créer l'assignation (disponible pour les livreurs AlDi)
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
            estimated_duration_minutes,
            created_at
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
            GREATEST(15, (v_distance * 3)::INTEGER), -- ~20km/h pour moto
            NOW()
        ) ON CONFLICT (order_id) DO NOTHING;
        
        RAISE NOTICE 'Assignment créé pour commande % (mode: %)', NEW.id, NEW.delivery_mode;
    ELSE
        -- Log pour debug: commande ignorée car pas en mode aldi_delivery
        RAISE NOTICE 'Pas d''assignment pour commande % (mode: %)', NEW.id, NEW.delivery_mode;
    END IF;
    
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    -- Log l'erreur mais ne pas bloquer la commande
    RAISE WARNING 'Erreur création assignment pour commande %: %', NEW.id, SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- 2. RECRÉER LE TRIGGER
-- ============================================
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
DROP TRIGGER IF EXISTS create_delivery_assignment_trigger ON orders;

CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ============================================
-- 3. SUPPRIMER LES ASSIGNMENTS INCORRECTS
-- Supprimer les assignments pour les commandes qui ne sont PAS en mode aldi_delivery
-- ============================================

-- D'abord, voir combien d'assignments incorrects existent
SELECT 'ASSIGNMENTS À SUPPRIMER (commandes non-aldi):' as info;
SELECT 
    da.id as assignment_id,
    o.id as order_id,
    o.delivery_mode,
    o.status as order_status,
    da.status as assignment_status,
    da.created_at
FROM delivery_assignments da
JOIN orders o ON o.id = da.order_id
WHERE o.delivery_mode NOT IN ('aldi_delivery', 'yiika_delivery')
   OR o.delivery_mode IS NULL;

-- Puis supprimer uniquement ceux qui sont encore en 'pending' (pas assignés)
DELETE FROM delivery_assignments
WHERE order_id IN (
    SELECT o.id FROM orders o 
    WHERE o.delivery_mode NOT IN ('aldi_delivery', 'yiika_delivery')
       OR o.delivery_mode IS NULL
)
AND status = 'pending'
AND delivery_person_id IS NULL;

-- ============================================
-- 4. VÉRIFICATION FINALE
-- ============================================
SELECT 'ASSIGNMENTS RESTANTS (tous doivent être aldi_delivery):' as info;
SELECT 
    da.id,
    da.status,
    o.delivery_mode,
    o.delivery_address,
    da.created_at
FROM delivery_assignments da
JOIN orders o ON o.id = da.order_id
WHERE da.status = 'pending'
ORDER BY da.created_at DESC
LIMIT 20;

-- Stats globales
SELECT 
    o.delivery_mode,
    COUNT(da.id) as nb_assignments
FROM delivery_assignments da
JOIN orders o ON o.id = da.order_id
WHERE da.status = 'pending'
GROUP BY o.delivery_mode;

-- ============================================
-- RAPPEL DES MODES DE LIVRAISON
-- ============================================
-- - 'pickup' : Le client récupère lui-même (PAS de livreur)
-- - 'vendor_delivery' : Le vendeur livre lui-même (PAS de livreur AlDi)
-- - 'aldi_delivery' : Livraison par un livreur AlDi (SEUL mode visible aux livreurs)
-- - 'yiika_delivery' : Ancien nom, équivalent à aldi_delivery
-- ============================================

COMMENT ON FUNCTION create_delivery_assignment_on_order() IS 
    'Crée automatiquement un assignment UNIQUEMENT quand le client choisit la livraison AlDi (delivery_mode = aldi_delivery)';
