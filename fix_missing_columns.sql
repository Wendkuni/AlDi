-- ============================================
-- DIAGNOSTIC ET FIX - Colonnes manquantes
-- À exécuter dans Supabase SQL Editor
-- ============================================

-- ============================================
-- 1. VÉRIFIER LES COLONNES DE LA TABLE ORDERS
-- ============================================
SELECT '=== COLONNES ORDERS ===' as section;
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'orders' AND table_schema = 'public'
ORDER BY ordinal_position;

-- ============================================
-- 2. VÉRIFIER LES COLONNES DE DELIVERY_ASSIGNMENTS
-- ============================================
SELECT '=== COLONNES DELIVERY_ASSIGNMENTS ===' as section;
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'delivery_assignments' AND table_schema = 'public'
ORDER BY ordinal_position;

-- ============================================
-- 3. VÉRIFIER LES COLONNES DE SHOPS
-- ============================================
SELECT '=== COLONNES SHOPS ===' as section;
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'shops' AND table_schema = 'public'
ORDER BY ordinal_position;

-- ============================================
-- 4. AJOUTER LES COLONNES MANQUANTES SUR ORDERS
-- ============================================

-- customer_name
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'customer_name') THEN
        ALTER TABLE orders ADD COLUMN customer_name TEXT;
    END IF;
END $$;

-- customer_phone
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'customer_phone') THEN
        ALTER TABLE orders ADD COLUMN customer_phone TEXT;
    END IF;
END $$;

-- delivery_latitude
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_latitude') THEN
        ALTER TABLE orders ADD COLUMN delivery_latitude DOUBLE PRECISION;
    END IF;
END $$;

-- delivery_longitude
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_longitude') THEN
        ALTER TABLE orders ADD COLUMN delivery_longitude DOUBLE PRECISION;
    END IF;
END $$;

-- delivery_fee
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'delivery_fee') THEN
        ALTER TABLE orders ADD COLUMN delivery_fee INTEGER DEFAULT 500;
    END IF;
END $$;

-- shop_id
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' AND column_name = 'shop_id') THEN
        ALTER TABLE orders ADD COLUMN shop_id UUID REFERENCES shops(id);
    END IF;
END $$;

-- ============================================
-- 5. AJOUTER LES COLONNES MANQUANTES SUR SHOPS
-- ============================================

-- latitude
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'shops' AND column_name = 'latitude') THEN
        ALTER TABLE shops ADD COLUMN latitude DOUBLE PRECISION;
    END IF;
END $$;

-- longitude
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'shops' AND column_name = 'longitude') THEN
        ALTER TABLE shops ADD COLUMN longitude DOUBLE PRECISION;
    END IF;
END $$;

-- ============================================
-- 6. AJOUTER COLONNES SUR DELIVERY_ASSIGNMENTS
-- ============================================

-- delivery_fee
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_fee') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_fee INTEGER DEFAULT 500;
    END IF;
END $$;

-- delivered_at
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'delivered_at') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivered_at TIMESTAMPTZ;
    END IF;
END $$;

-- assigned_at
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'assigned_at') THEN
        ALTER TABLE delivery_assignments ADD COLUMN assigned_at TIMESTAMPTZ;
    END IF;
END $$;

-- ============================================
-- 7. TEST SIMPLE DE REQUÊTE
-- ============================================
SELECT '=== TEST REQUÊTE SIMPLE ===' as section;

SELECT 
    da.id,
    da.status,
    da.delivery_person_id,
    o.id as order_id,
    o.delivery_address
FROM delivery_assignments da
LEFT JOIN orders o ON o.id = da.order_id
LIMIT 5;

-- ============================================
-- 8. VÉRIFICATION FINALE
-- ============================================
SELECT 'Colonnes ajoutées avec succès!' as result;
