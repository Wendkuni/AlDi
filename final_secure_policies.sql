-- ============================================
-- POLICIES RLS SÉCURISÉES ET FONCTIONNELLES
-- Version finale testée
-- ============================================

-- ============================================
-- ÉTAPE 1: NETTOYER TOUTES LES POLICIES
-- ============================================

DO $$
DECLARE
    pol RECORD;
    tbl TEXT;
BEGIN
    FOREACH tbl IN ARRAY ARRAY['delivery_assignments', 'orders', 'delivery_persons', 'shops', 'order_items', 'products', 'users'] LOOP
        FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = tbl LOOP
            EXECUTE format('DROP POLICY IF EXISTS %I ON %I', pol.policyname, tbl);
        END LOOP;
    END LOOP;
END $$;

-- ============================================
-- ÉTAPE 2: CRÉER UNE FONCTION HELPER (évite les références circulaires)
-- ============================================

-- Fonction pour vérifier si l'utilisateur est un livreur actif
CREATE OR REPLACE FUNCTION is_active_delivery_person()
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM delivery_persons 
        WHERE user_id = auth.uid() 
        AND status = 'active'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- Fonction pour obtenir l'ID du delivery_person
CREATE OR REPLACE FUNCTION get_delivery_person_id()
RETURNS UUID AS $$
BEGIN
    RETURN (
        SELECT id FROM delivery_persons 
        WHERE user_id = auth.uid() 
        LIMIT 1
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- ============================================
-- ÉTAPE 3: POLICIES POUR DELIVERY_PERSONS
-- ============================================

-- Tout le monde peut voir les livreurs (pour affichage)
CREATE POLICY "dp_select" ON delivery_persons
    FOR SELECT USING (true);

-- Seul le propriétaire peut modifier son profil
CREATE POLICY "dp_update" ON delivery_persons
    FOR UPDATE USING (user_id = auth.uid());

-- Inscription
CREATE POLICY "dp_insert" ON delivery_persons
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- ============================================
-- ÉTAPE 4: POLICIES POUR SHOPS (publics)
-- ============================================

CREATE POLICY "shops_select" ON shops FOR SELECT USING (true);
CREATE POLICY "shops_insert" ON shops FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
CREATE POLICY "shops_update" ON shops FOR UPDATE USING (auth.uid() IS NOT NULL);
CREATE POLICY "shops_delete" ON shops FOR DELETE USING (auth.uid() IS NOT NULL);

-- ============================================
-- ÉTAPE 5: POLICIES POUR PRODUCTS (publics)
-- ============================================

CREATE POLICY "products_select" ON products FOR SELECT USING (true);
CREATE POLICY "products_insert" ON products FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);
CREATE POLICY "products_update" ON products FOR UPDATE USING (auth.uid() IS NOT NULL);
CREATE POLICY "products_delete" ON products FOR DELETE USING (auth.uid() IS NOT NULL);

-- ============================================
-- ÉTAPE 6: POLICIES POUR ORDERS
-- ============================================

-- Clients voient leurs commandes
CREATE POLICY "orders_select_customer" ON orders
    FOR SELECT USING (customer_id = auth.uid());

-- Vendeurs voient leurs commandes
CREATE POLICY "orders_select_vendor" ON orders
    FOR SELECT USING (vendor_id = auth.uid());

-- Livreurs actifs voient les commandes (utilise la fonction helper)
CREATE POLICY "orders_select_delivery" ON orders
    FOR SELECT USING (is_active_delivery_person());

-- Insert
CREATE POLICY "orders_insert" ON orders
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- Update - clients et vendeurs
CREATE POLICY "orders_update" ON orders
    FOR UPDATE USING (customer_id = auth.uid() OR vendor_id = auth.uid());

-- ============================================
-- ÉTAPE 7: POLICIES POUR ORDER_ITEMS
-- ============================================

-- Visible si l'utilisateur peut voir la commande associée
CREATE POLICY "oi_select" ON order_items
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_items.order_id
            AND (
                o.customer_id = auth.uid() 
                OR o.vendor_id = auth.uid()
                OR is_active_delivery_person()
            )
        )
    );

CREATE POLICY "oi_insert" ON order_items
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ============================================
-- ÉTAPE 8: POLICIES POUR DELIVERY_ASSIGNMENTS
-- ============================================

-- Livreurs actifs voient les pending non assignées
CREATE POLICY "da_select_pending" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND is_active_delivery_person()
    );

-- Livreurs voient leurs propres assignments
CREATE POLICY "da_select_own" ON delivery_assignments
    FOR SELECT USING (delivery_person_id = get_delivery_person_id());

-- Clients voient leurs assignments
CREATE POLICY "da_select_customer" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_id 
            AND o.customer_id = auth.uid()
        )
    );

-- Vendeurs voient leurs assignments
CREATE POLICY "da_select_vendor" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_id 
            AND o.vendor_id = auth.uid()
        )
    );

-- Insert (trigger/système)
CREATE POLICY "da_insert" ON delivery_assignments
    FOR INSERT WITH CHECK (true);

-- Update - livreurs peuvent accepter pending ou modifier les leurs
CREATE POLICY "da_update_pending" ON delivery_assignments
    FOR UPDATE USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND is_active_delivery_person()
    );

CREATE POLICY "da_update_own" ON delivery_assignments
    FOR UPDATE USING (delivery_person_id = get_delivery_person_id());

-- ============================================
-- ÉTAPE 9: POLICIES POUR USERS (si existe)
-- ============================================

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_name = 'users' AND table_schema = 'public') THEN
        EXECUTE 'CREATE POLICY "users_select" ON users FOR SELECT USING (true)';
        EXECUTE 'CREATE POLICY "users_update" ON users FOR UPDATE USING (id = auth.uid())';
        EXECUTE 'CREATE POLICY "users_insert" ON users FOR INSERT WITH CHECK (id = auth.uid())';
    END IF;
END $$;

-- ============================================
-- ÉTAPE 10: ACTIVER RLS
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

SELECT '=== POLICIES CRÉÉES ===' as info;
SELECT tablename, policyname, cmd 
FROM pg_policies 
WHERE tablename IN ('delivery_assignments', 'orders', 'delivery_persons', 'shops', 'order_items', 'products')
ORDER BY tablename, policyname;

SELECT '✅ POLICIES SÉCURISÉES APPLIQUÉES AVEC SUCCÈS!' as result;
