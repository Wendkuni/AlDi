-- ============================================
-- FIX COMPLET: Trigger + Création des assignments manquants
-- À exécuter dans Supabase SQL Editor
-- ============================================

-- ============================================
-- 1. VÉRIFIER LES COMMANDES SANS ASSIGNMENT
-- ============================================
SELECT 'COMMANDES SANS ASSIGNMENT:' as info;
SELECT 
    o.id,
    o.status,
    o.delivery_type,
    o.delivery_address,
    o.created_at
FROM orders o
LEFT JOIN delivery_assignments da ON da.order_id = o.id
WHERE da.id IS NULL
ORDER BY o.created_at DESC
LIMIT 20;

-- ============================================
-- 2. CRÉER LA FONCTION DU TRIGGER
-- ============================================
CREATE OR REPLACE FUNCTION create_delivery_assignment_on_order()
RETURNS TRIGGER AS $$
BEGIN
    -- Créer une assignment pour toute nouvelle commande avec livraison
    -- (delivery_type peut être 'delivery', 'direct', ou null si livraison par défaut)
    IF NEW.delivery_type IS NULL OR NEW.delivery_type = 'delivery' OR NEW.delivery_type = 'direct' THEN
        INSERT INTO delivery_assignments (
            order_id,
            status,
            delivery_address,
            delivery_fee,
            created_at
        ) VALUES (
            NEW.id,
            'pending',
            COALESCE(NEW.delivery_address, 'Adresse à confirmer'),
            COALESCE(NEW.delivery_fee, 500),
            NOW()
        );
    END IF;
    
    RETURN NEW;
EXCEPTION WHEN OTHERS THEN
    -- Log l'erreur mais ne pas bloquer la commande
    RAISE WARNING 'Erreur création assignment: %', SQLERRM;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- 3. RECRÉER LE TRIGGER
-- ============================================
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
DROP TRIGGER IF EXISTS create_delivery_assignment_trigger ON orders;

CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- ============================================
-- 4. CRÉER LES ASSIGNMENTS MANQUANTS POUR LES COMMANDES EXISTANTES
-- ============================================
INSERT INTO delivery_assignments (order_id, status, delivery_address, delivery_fee, created_at)
SELECT 
    o.id,
    'pending',
    COALESCE(o.delivery_address, 'Adresse à confirmer'),
    COALESCE(o.delivery_fee, 500),
    NOW()
FROM orders o
LEFT JOIN delivery_assignments da ON da.order_id = o.id
WHERE da.id IS NULL
AND o.status NOT IN ('delivered', 'cancelled', 'completed')
ON CONFLICT DO NOTHING;

-- ============================================
-- 5. VÉRIFICATION
-- ============================================
SELECT 'ASSIGNMENTS APRÈS FIX:' as info;
SELECT 
    da.id,
    da.status,
    da.delivery_person_id,
    o.delivery_address,
    o.total_amount
FROM delivery_assignments da
JOIN orders o ON o.id = da.order_id
ORDER BY da.created_at DESC
LIMIT 10;

SELECT 'TOTAL ASSIGNMENTS:' as info, COUNT(*) as total FROM delivery_assignments;
SELECT 'PENDING ASSIGNMENTS:' as info, COUNT(*) as total FROM delivery_assignments WHERE status = 'pending' AND delivery_person_id IS NULL;

SELECT 'FIX TRIGGER ET ASSIGNMENTS TERMINÉ!' as result;
