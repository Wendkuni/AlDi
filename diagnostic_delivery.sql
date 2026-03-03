-- ============================================
-- DIAGNOSTIC COMPLET - Problème commandes livreur
-- À exécuter dans Supabase SQL Editor
-- ============================================

-- ============================================
-- ÉTAPE 1: Vérifier les delivery_assignments existantes
-- ============================================
SELECT '=== 1. DELIVERY ASSIGNMENTS ===' as section;

SELECT 
    da.id,
    da.order_id,
    da.status,
    da.delivery_person_id,
    da.created_at
FROM delivery_assignments da
ORDER BY da.created_at DESC
LIMIT 10;

-- Compter par statut
SELECT 
    status,
    COUNT(*) as count
FROM delivery_assignments
GROUP BY status;

-- ============================================
-- ÉTAPE 2: Vérifier les commandes avec delivery_type
-- ============================================
SELECT '=== 2. COMMANDES RÉCENTES ===' as section;

SELECT 
    o.id,
    o.status as order_status,
    o.delivery_type,
    o.customer_id,
    o.vendor_id,
    o.created_at
FROM orders o
ORDER BY o.created_at DESC
LIMIT 10;

-- ============================================
-- ÉTAPE 3: Vérifier les livreurs
-- ============================================
SELECT '=== 3. LIVREURS ===' as section;

SELECT 
    dp.id as delivery_person_id,
    dp.user_id,
    dp.status as dp_status,
    dp.is_available,
    u.raw_user_meta_data->>'full_name' as name
FROM delivery_persons dp
LEFT JOIN auth.users u ON u.id = dp.user_id;

-- ============================================
-- ÉTAPE 4: Vérifier les triggers sur orders
-- ============================================
SELECT '=== 4. TRIGGERS SUR ORDERS ===' as section;

SELECT 
    trigger_name,
    event_manipulation,
    action_timing
FROM information_schema.triggers
WHERE event_object_table = 'orders';

-- ============================================
-- ÉTAPE 5: Vérifier RLS activé
-- ============================================
SELECT '=== 5. RLS STATUS ===' as section;

SELECT 
    tablename,
    rowsecurity
FROM pg_tables
WHERE tablename IN ('orders', 'delivery_assignments', 'shops', 'order_items', 'delivery_persons')
AND schemaname = 'public';

-- ============================================
-- ÉTAPE 6: Lister TOUTES les policies sur ces tables
-- ============================================
SELECT '=== 6. TOUTES LES POLICIES ===' as section;

SELECT 
    tablename,
    policyname,
    permissive,
    cmd,
    qual
FROM pg_policies
WHERE tablename IN ('orders', 'delivery_assignments', 'shops', 'order_items')
ORDER BY tablename, policyname;

-- ============================================
-- ÉTAPE 7: Vérifier si le trigger crée bien les assignments
-- ============================================
SELECT '=== 7. COMMANDES SANS ASSIGNMENT ===' as section;

SELECT 
    o.id as order_id,
    o.status,
    o.delivery_type,
    o.created_at,
    da.id as assignment_id
FROM orders o
LEFT JOIN delivery_assignments da ON da.order_id = o.id
WHERE da.id IS NULL
AND o.delivery_type = 'delivery'
ORDER BY o.created_at DESC
LIMIT 10;

-- ============================================
-- ÉTAPE 8: Test de visibilité (simuler requête livreur)
-- ============================================
SELECT '=== 8. ASSIGNMENTS PENDING DISPONIBLES ===' as section;

SELECT 
    da.id,
    da.order_id,
    da.status,
    da.delivery_person_id,
    o.delivery_address,
    o.total_amount
FROM delivery_assignments da
LEFT JOIN orders o ON o.id = da.order_id
WHERE da.status = 'pending'
AND da.delivery_person_id IS NULL;

-- ============================================
-- FIN DU DIAGNOSTIC
-- ============================================
SELECT 'Diagnostic terminé - Vérifiez les résultats ci-dessus' as result;
