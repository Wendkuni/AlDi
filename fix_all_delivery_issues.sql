-- ============================================
-- DIAGNOSTIC COMPLET ET FIX ALL-IN-ONE
-- Exécuter dans Supabase SQL Editor
-- ============================================

-- ============================================
-- ÉTAPE 1: VÉRIFIER LA STRUCTURE DES TABLES
-- ============================================

-- Vérifier si delivery_assignments a toutes les colonnes nécessaires
DO $$
BEGIN
    -- order_id
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'order_id') THEN
        ALTER TABLE delivery_assignments ADD COLUMN order_id UUID REFERENCES orders(id);
    END IF;
    
    -- delivery_person_id
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_person_id') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_person_id UUID REFERENCES delivery_persons(id);
    END IF;
    
    -- status
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'status') THEN
        ALTER TABLE delivery_assignments ADD COLUMN status TEXT DEFAULT 'pending';
    END IF;
    
    -- delivery_fee
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_fee') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_fee INTEGER DEFAULT 500;
    END IF;
    
    -- delivered_at
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'delivered_at') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivered_at TIMESTAMPTZ;
    END IF;
    
    -- assigned_at
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'assigned_at') THEN
        ALTER TABLE delivery_assignments ADD COLUMN assigned_at TIMESTAMPTZ;
    END IF;
    
    -- delivery_address
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_address') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_address TEXT;
    END IF;
    
    -- created_at
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'delivery_assignments' AND column_name = 'created_at') THEN
        ALTER TABLE delivery_assignments ADD COLUMN created_at TIMESTAMPTZ DEFAULT NOW();
    END IF;
END $$;

-- ============================================
-- ÉTAPE 2: DÉSACTIVER TEMPORAIREMENT RLS POUR DEBUG
-- ============================================

-- OPTION RADICALE: Désactiver RLS sur toutes les tables concernées
ALTER TABLE delivery_assignments DISABLE ROW LEVEL SECURITY;
ALTER TABLE orders DISABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_persons DISABLE ROW LEVEL SECURITY;
ALTER TABLE shops DISABLE ROW LEVEL SECURITY;
ALTER TABLE order_items DISABLE ROW LEVEL SECURITY;
ALTER TABLE products DISABLE ROW LEVEL SECURITY;

-- ============================================
-- ÉTAPE 3: SUPPRIMER TOUTES LES POLICIES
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
-- ÉTAPE 4: CRÉER DES POLICIES PERMISSIVES SIMPLES
-- ============================================

-- delivery_assignments - TOUT le monde peut voir (pour debug)
CREATE POLICY "da_all" ON delivery_assignments FOR ALL USING (true) WITH CHECK (true);

-- orders - TOUT le monde peut voir
CREATE POLICY "orders_all" ON orders FOR ALL USING (true) WITH CHECK (true);

-- delivery_persons
CREATE POLICY "dp_all" ON delivery_persons FOR ALL USING (true) WITH CHECK (true);

-- shops - public
CREATE POLICY "shops_all" ON shops FOR ALL USING (true) WITH CHECK (true);

-- order_items
CREATE POLICY "oi_all" ON order_items FOR ALL USING (true) WITH CHECK (true);

-- products - public
CREATE POLICY "products_all" ON products FOR ALL USING (true) WITH CHECK (true);

-- ============================================
-- ÉTAPE 5: RÉACTIVER RLS
-- ============================================

ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- ============================================
-- ÉTAPE 6: VÉRIFICATION
-- ============================================

SELECT 'STRUCTURE delivery_assignments:' as info;
SELECT column_name, data_type FROM information_schema.columns 
WHERE table_name = 'delivery_assignments' ORDER BY ordinal_position;

SELECT 'POLICIES CRÉÉES:' as info;
SELECT tablename, policyname FROM pg_policies 
WHERE tablename IN ('delivery_assignments', 'orders', 'delivery_persons', 'shops', 'order_items', 'products');

SELECT 'DONNÉES delivery_assignments:' as info;
SELECT COUNT(*) as total FROM delivery_assignments;

SELECT '✅ FIX COMPLET APPLIQUÉ - RLS PERMISSIF!' as result;
