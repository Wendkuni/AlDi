-- ============================================
-- FIX COMPLET: Visibilité des commandes pour les livreurs
-- À exécuter dans Supabase SQL Editor
-- ============================================

-- Le problème: Les livreurs ne peuvent pas voir les commandes
-- car les RLS sur "orders", "shops", "order_items", "products" bloquent l'accès.

-- ============================================
-- 1. CORRIGER LA POLITIQUE RLS SUR ORDERS
-- ============================================

-- Supprimer TOUTES les anciennes politiques sur orders (pour éviter les conflits)
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'orders' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON orders', pol.policyname);
    END LOOP;
END $$;

-- Créer des politiques propres pour orders

-- 1. Les clients peuvent voir leurs propres commandes
CREATE POLICY "orders_select_customer" ON orders
    FOR SELECT USING (auth.uid() = customer_id);

-- 2. Les vendeurs peuvent voir les commandes de leurs produits
CREATE POLICY "orders_select_vendor" ON orders
    FOR SELECT USING (auth.uid() = vendor_id);

-- 3. Les livreurs ACTIFS peuvent voir TOUTES les commandes qui ont une delivery_assignment
CREATE POLICY "orders_select_delivery" ON orders
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
        )
        AND EXISTS (
            SELECT 1 FROM delivery_assignments da
            WHERE da.order_id = orders.id
        )
    );

-- 4. Politique pour INSERT (checkout)
CREATE POLICY "orders_insert" ON orders
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- 5. Politique pour UPDATE
CREATE POLICY "orders_update_customer" ON orders
    FOR UPDATE USING (auth.uid() = customer_id);

CREATE POLICY "orders_update_vendor" ON orders
    FOR UPDATE USING (auth.uid() = vendor_id);

-- ============================================
-- 2. CORRIGER LES POLITIQUES SUR SHOPS
-- ============================================

-- Supprimer toutes les policies sur shops
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'shops' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON shops', pol.policyname);
    END LOOP;
END $$;

CREATE POLICY "shops_select_all" ON shops
    FOR SELECT USING (true);

-- ============================================
-- 3. CORRIGER LES POLITIQUES SUR ORDER_ITEMS
-- ============================================

DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'order_items' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON order_items', pol.policyname);
    END LOOP;
END $$;

-- Les order_items suivent la visibilité de orders
CREATE POLICY "order_items_select" ON order_items
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_items.order_id
        )
    );

CREATE POLICY "order_items_insert" ON order_items
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================
-- 4. CORRIGER LES POLITIQUES SUR PRODUCTS
-- ============================================

-- Supprimer toutes les policies sur products
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'products' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON products', pol.policyname);
    END LOOP;
END $$;

CREATE POLICY "products_select_all" ON products
    FOR SELECT USING (true);

CREATE POLICY "products_insert" ON products
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

CREATE POLICY "products_update" ON products
    FOR UPDATE USING (auth.uid() IS NOT NULL);

CREATE POLICY "products_delete" ON products
    FOR DELETE USING (auth.uid() IS NOT NULL);

-- ============================================
-- 5. VÉRIFIER/CORRIGER DELIVERY_ASSIGNMENTS
-- ============================================

DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'delivery_assignments' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON delivery_assignments', pol.policyname);
    END LOOP;
END $$;

-- Les clients voient leurs assignments
CREATE POLICY "da_select_customer" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders 
            WHERE orders.id = delivery_assignments.order_id 
            AND orders.customer_id = auth.uid()
        )
    );

-- Les vendeurs voient les assignments de leurs commandes
CREATE POLICY "da_select_vendor" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders 
            WHERE orders.id = delivery_assignments.order_id 
            AND orders.vendor_id = auth.uid()
        )
    );

-- Les livreurs actifs voient les assignments pending (non assignées)
CREATE POLICY "da_select_pending" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
        )
    );

-- Les livreurs voient leurs propres assignments
CREATE POLICY "da_select_own" ON delivery_assignments
    FOR SELECT USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- INSERT pour création automatique
CREATE POLICY "da_insert" ON delivery_assignments
    FOR INSERT WITH CHECK (true);

-- UPDATE pour les livreurs (accepter/mettre à jour)
CREATE POLICY "da_update_own" ON delivery_assignments
    FOR UPDATE USING (
        delivery_person_id IN (
            SELECT id FROM delivery_persons WHERE user_id = auth.uid()
        )
    );

-- UPDATE pour accepter une pending
CREATE POLICY "da_update_pending" ON delivery_assignments
    FOR UPDATE USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND EXISTS (
            SELECT 1 FROM delivery_persons 
            WHERE user_id = auth.uid() 
            AND status = 'active'
        )
    );

-- ============================================
-- 6. S'ASSURER QUE RLS EST ACTIVÉ
-- ============================================

ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- ============================================
-- 7. VÉRIFICATION FINALE
-- ============================================

SELECT 
    tablename,
    policyname,
    cmd
FROM pg_policies
WHERE tablename IN ('orders', 'delivery_assignments', 'shops', 'order_items', 'products')
ORDER BY tablename, policyname;

SELECT 'FIX COMPLET APPLIQUÉ!' as result;
