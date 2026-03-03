-- ============================================
-- TEST RAPIDE - Voir les données livreur
-- ============================================

-- 1. Combien de delivery_assignments existent ?
SELECT 'DELIVERY_ASSIGNMENTS:' as info, COUNT(*) as total FROM delivery_assignments;

-- 2. Combien sont en pending ?
SELECT 'PENDING:' as info, COUNT(*) as total 
FROM delivery_assignments 
WHERE status = 'pending' AND delivery_person_id IS NULL;

-- 3. Détail des assignments
SELECT 
    da.id,
    da.status,
    da.delivery_person_id,
    da.order_id,
    o.delivery_address,
    o.total_amount
FROM delivery_assignments da
LEFT JOIN orders o ON o.id = da.order_id
ORDER BY da.created_at DESC
LIMIT 10;

-- 4. Liste des livreurs
SELECT id, user_id, status, is_available 
FROM delivery_persons;
