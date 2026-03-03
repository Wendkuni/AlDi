-- ============================================
-- FIX: Visibilité des commandes pour les clients
-- ============================================

-- 1. Vérifier vos commandes existantes
SELECT 
    id,
    customer_id,
    status,
    total_amount,
    created_at
FROM orders
ORDER BY created_at DESC
LIMIT 5;

-- 2. Vérifier les policies actuelles sur orders
SELECT policyname, cmd, qual 
FROM pg_policies 
WHERE tablename = 'orders';

-- 3. SUPPRIMER les anciennes policies problématiques
DROP POLICY IF EXISTS "Users can view their own orders" ON orders;
DROP POLICY IF EXISTS "Customers can view own orders" ON orders;
DROP POLICY IF EXISTS "customers_view_own_orders" ON orders;
DROP POLICY IF EXISTS "Vendors can view orders for their products" ON orders;

-- 4. CRÉER une policy claire pour que les clients voient leurs commandes
CREATE POLICY "Customers can view own orders" ON orders
    FOR SELECT USING (
        customer_id = auth.uid()
    );

-- 5. Policy pour que les vendeurs voient les commandes de leurs produits
CREATE POLICY "Vendors can view orders for their products" ON orders
    FOR SELECT USING (
        vendor_id = auth.uid()
    );

-- 6. S'assurer que RLS est activé
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

-- 7. Vérifier que les nouvelles policies sont en place
SELECT policyname, cmd, qual 
FROM pg_policies 
WHERE tablename = 'orders';

SELECT 'Policies orders corrigées!' as result;
