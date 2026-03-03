-- ============================================
-- RETOUR AUX POLICIES PERMISSIVES QUI MARCHENT
-- ============================================

-- Supprimer toutes les policies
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

-- Policies permissives simples
CREATE POLICY "da_all" ON delivery_assignments FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "orders_all" ON orders FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "dp_all" ON delivery_persons FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "shops_all" ON shops FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "oi_all" ON order_items FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "products_all" ON products FOR ALL USING (true) WITH CHECK (true);

-- Activer RLS
ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

SELECT '✅ POLICIES PERMISSIVES RESTAURÉES!' as result;
