-- =====================================================
-- SCRIPT DE VÉRIFICATION DU SYSTÈME DE LIVRAISON AlDi
-- À exécuter dans Supabase SQL Editor pour diagnostiquer
-- =====================================================

-- 1. VÉRIFIER QUE LA TABLE delivery_assignments EXISTE
SELECT 
    column_name, 
    data_type, 
    is_nullable
FROM information_schema.columns 
WHERE table_name = 'delivery_assignments'
ORDER BY ordinal_position;

-- 2. VÉRIFIER QUE LE TRIGGER EXISTE
SELECT 
    trigger_name, 
    event_manipulation, 
    event_object_table,
    action_timing
FROM information_schema.triggers 
WHERE trigger_name LIKE '%delivery%';

-- 3. VÉRIFIER LES RLS POLICIES SUR delivery_assignments
SELECT 
    policyname, 
    tablename, 
    cmd
FROM pg_policies 
WHERE tablename = 'delivery_assignments';

-- 4. VÉRIFIER LES LIVRAISONS EN ATTENTE (pending)
SELECT 
    da.id,
    da.order_id,
    da.status,
    da.pickup_address,
    da.delivery_address,
    da.delivery_fee,
    da.delivery_person_id,
    da.created_at
FROM delivery_assignments da
WHERE da.status = 'pending'
ORDER BY da.created_at DESC
LIMIT 10;

-- 5. VÉRIFIER LES LIVREURS ACTIFS
SELECT 
    dp.id,
    dp.user_id,
    dp.full_name,
    dp.phone,
    dp.status,
    dp.is_available,
    dp.total_deliveries,
    dp.rating
FROM delivery_persons dp
WHERE dp.status = 'active';

-- 6. VÉRIFIER LES COMMANDES RÉCENTES AVEC MODE AlDi
SELECT 
    o.id,
    o.delivery_mode,
    o.delivery_address,
    o.shop_id,
    o.status,
    o.total_amount,
    o.created_at,
    da.id as assignment_id,
    da.status as assignment_status
FROM orders o
LEFT JOIN delivery_assignments da ON da.order_id = o.id
WHERE o.delivery_mode IN ('aldi_delivery', 'yiika_delivery')
ORDER BY o.created_at DESC
LIMIT 10;

-- 7. VÉRIFIER QUE LA FONCTION accept_delivery_assignment EXISTE
SELECT 
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name = 'accept_delivery_assignment'
AND routine_schema = 'public';

-- 8. VÉRIFIER QUE LA FONCTION update_delivery_status EXISTE
SELECT 
    routine_name,
    routine_type
FROM information_schema.routines 
WHERE routine_name = 'update_delivery_status'
AND routine_schema = 'public';

-- 9. CRÉER UN LIVREUR DE TEST (si besoin)
-- Décommenter pour exécuter:
/*
INSERT INTO delivery_persons (
    user_id,
    full_name,
    phone,
    vehicle_type,
    license_plate,
    status,
    is_available
) VALUES (
    '00000000-0000-0000-0000-000000000000', -- Remplacer par l'ID utilisateur réel
    'Livreur Test AlDi',
    '+22500000000',
    'motorcycle',
    'AB-1234-CI',
    'active',
    true
) ON CONFLICT (user_id) DO UPDATE SET
    status = 'active',
    is_available = true;
*/

-- 10. TESTER MANUELLEMENT L'INSERTION D'UNE ASSIGNATION
-- Décommenter pour tester:
/*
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
) VALUES (
    '00000000-0000-0000-0000-000000000000', -- Remplacer par un order_id réel
    'pending',
    5.359952,
    -4.008256,
    'Adresse boutique test',
    5.369952,
    -4.018256,
    'Adresse livraison test',
    1000,
    30
);
*/
