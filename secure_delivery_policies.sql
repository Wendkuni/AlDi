-- ============================================
-- POLITIQUES RLS SÉCURISÉES MAIS FONCTIONNELLES
-- À exécuter après avoir confirmé que tout marche
-- ============================================

-- ============================================
-- 1. SUPPRIMER LES POLICIES PERMISSIVES
-- ============================================

DO $$
DECLARE
    pol RECORD;
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY['delivery_assignments', 'orders', 'delivery_persons', 'shops', 'order_items', 'products'] LOOP
        FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = tbl LOOP
            EXECUTE format('DROP POLICY IF EXISTS %I ON %I', pol.policyname, tbl);
        END LOOP;
    END LOOP;
END $$;

-- ============================================
-- 2. POLICIES POUR DELIVERY_ASSIGNMENTS
-- ============================================

-- Livreurs actifs peuvent voir les assignments pending (non assignées)
CREATE POLICY "da_select_pending" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' AND delivery_person_id IS NULL
        AND EXISTS (SELECT 1 FROM delivery_persons WHERE user_id = auth.uid() AND status = 'active')
    );

-- Livreurs voient leurs propres assignments (en cours ou terminées)
CREATE POLICY "da_select_own" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (SELECT 1 FROM delivery_persons WHERE id = delivery_person_id AND user_id = auth.uid())
    );

-- Clients voient leurs assignments
CREATE POLICY "da_select_customer" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (SELECT 1 FROM orders WHERE id = order_id AND customer_id = auth.uid())
    );

-- Vendeurs voient leurs assignments
CREATE POLICY "da_select_vendor" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (SELECT 1 FROM orders WHERE id = order_id AND vendor_id = auth.uid())
    );

-- Insert (système/trigger)
CREATE POLICY "da_insert" ON delivery_assignments
    FOR INSERT WITH CHECK (true);

-- Update pour livreurs (accepter, mettre à jour statut)
CREATE POLICY "da_update" ON delivery_assignments
    FOR UPDATE USING (
        -- Peut updater si c'est une pending ou si c'est la sienne
        (status = 'pending' AND delivery_person_id IS NULL)
        OR EXISTS (SELECT 1 FROM delivery_persons WHERE id = delivery_person_id AND user_id = auth.uid())
    );

-- ============================================
-- 3. POLICIES POUR ORDERS
-- ============================================

-- Clients voient leurs commandes
CREATE POLICY "orders_select_customer" ON orders
    FOR SELECT USING (customer_id = auth.uid());

-- Vendeurs voient leurs commandes
CREATE POLICY "orders_select_vendor" ON orders
    FOR SELECT USING (vendor_id = auth.uid());

-- Livreurs actifs voient les commandes liées à leurs assignments
CREATE POLICY "orders_select_delivery" ON orders
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM delivery_persons dp
            WHERE dp.user_id = auth.uid() AND dp.status = 'active'
        )
        AND EXISTS (
            SELECT 1 FROM delivery_assignments da WHERE da.order_id = id
        )
    );

-- Insert (checkout)
CREATE POLICY "orders_insert" ON orders
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- Update
CREATE POLICY "orders_update" ON orders
    FOR UPDATE USING (customer_id = auth.uid() OR vendor_id = auth.uid());

-- ============================================
-- 4. POLICIES POUR DELIVERY_PERSONS
-- ============================================

-- Chacun voit son propre profil
CREATE POLICY "dp_select_own" ON delivery_persons
    FOR SELECT USING (user_id = auth.uid());

-- Tout le monde peut voir les livreurs actifs (pour info)
CREATE POLICY "dp_select_active" ON delivery_persons
    FOR SELECT USING (status = 'active');

-- Chacun peut modifier son profil
CREATE POLICY "dp_update_own" ON delivery_persons
    FOR UPDATE USING (user_id = auth.uid());

-- Inscription livreur
CREATE POLICY "dp_insert" ON delivery_persons
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- ============================================
-- 5. POLICIES PUBLIQUES (données non sensibles)
-- ============================================

-- Shops - visibles par tous
CREATE POLICY "shops_select" ON shops FOR SELECT USING (true);
CREATE POLICY "shops_insert" ON shops FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
CREATE POLICY "shops_update" ON shops FOR UPDATE USING (auth.uid() IS NOT NULL);
CREATE POLICY "shops_delete" ON shops FOR DELETE USING (auth.uid() IS NOT NULL);

-- Products - visibles par tous
CREATE POLICY "products_select" ON products FOR SELECT USING (true);
CREATE POLICY "products_insert" ON products FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
CREATE POLICY "products_update" ON products FOR UPDATE USING (auth.uid() IS NOT NULL);
CREATE POLICY "products_delete" ON products FOR DELETE USING (auth.uid() IS NOT NULL);

-- Order_items - suivent la visibilité de orders
CREATE POLICY "oi_select" ON order_items
    FOR SELECT USING (EXISTS (SELECT 1 FROM orders WHERE id = order_id));
CREATE POLICY "oi_insert" ON order_items
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================
-- 6. ACTIVER RLS
-- ============================================

ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- ============================================
-- VÉRIFICATION
-- ============================================

SELECT tablename, policyname, cmd FROM pg_policies 
WHERE tablename IN ('delivery_assignments', 'orders', 'delivery_persons', 'shops', 'order_items', 'products')
ORDER BY tablename, policyname;

SELECT '✅ POLICIES SÉCURISÉES APPLIQUÉES!' as result;
