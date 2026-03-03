-- ============================================
-- SCRIPT DE DEBUG - À exécuter dans Supabase SQL Editor
-- ============================================

-- 1. VÉRIFIER LES COMMANDES RÉCENTES
SELECT 
    o.id,
    o.customer_id,
    o.status,
    o.delivery_type,
    o.total_amount,
    o.created_at,
    u.email as customer_email
FROM orders o
LEFT JOIN auth.users u ON u.id = o.customer_id
ORDER BY o.created_at DESC
LIMIT 10;

-- 2. VÉRIFIER LES DELIVERY_ASSIGNMENTS
SELECT 
    da.id,
    da.order_id,
    da.status,
    da.delivery_person_id,
    da.created_at,
    o.id as order_uuid
FROM delivery_assignments da
LEFT JOIN orders o ON o.id = da.order_id
ORDER BY da.created_at DESC
LIMIT 10;

-- 3. VÉRIFIER LES LIVREURS ET LEUR STATUT
SELECT 
    dp.id,
    dp.user_id,
    dp.status,
    dp.is_available,
    dp.id_card_verified,
    u.email
FROM delivery_persons dp
LEFT JOIN auth.users u ON u.id = dp.user_id;

-- 4. VÉRIFIER SI LE TRIGGER EXISTS
SELECT 
    trigger_name,
    event_manipulation,
    event_object_table,
    action_statement
FROM information_schema.triggers
WHERE event_object_table = 'orders';

-- 5. VÉRIFIER LES RLS POLICIES SUR ORDERS
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd
FROM pg_policies
WHERE tablename = 'orders';

-- 6. VÉRIFIER LES RLS POLICIES SUR DELIVERY_ASSIGNMENTS
SELECT 
    schemaname,
    tablename,
    policyname,
    permissive,
    roles,
    cmd
FROM pg_policies
WHERE tablename = 'delivery_assignments';

-- 7. TEST: SIMULER LE TRIGGER MANUELLEMENT (si besoin)
-- Décommenter pour créer une assignment manuelle pour une commande sans assignment
-- NOTE: Adaptez selon votre schéma réel
/*
INSERT INTO delivery_assignments (order_id, status, delivery_address)
SELECT 
    o.id,
    'pending',
    o.delivery_address
FROM orders o
LEFT JOIN delivery_assignments da ON da.order_id = o.id
WHERE da.id IS NULL
AND o.delivery_type = 'direct';
*/

-- 8. ACTIVER LE TRIGGER SI DÉSACTIVÉ
DROP TRIGGER IF EXISTS trigger_create_delivery_assignment ON orders;
CREATE TRIGGER trigger_create_delivery_assignment
    AFTER INSERT ON orders
    FOR EACH ROW
    EXECUTE FUNCTION create_delivery_assignment_on_order();

-- Message de confirmation
SELECT 'Debug script exécuté avec succès!' as result;
