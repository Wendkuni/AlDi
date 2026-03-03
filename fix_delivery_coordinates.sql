-- Fix: S'assurer que les delivery_assignments ont les coordonnées GPS
-- Exécuter ce script dans Supabase SQL Editor

-- 1. Vérifier quelles colonnes existent dans delivery_assignments
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'delivery_assignments'
ORDER BY ordinal_position;

-- 2. Ajouter les colonnes manquantes si nécessaire
DO $$
BEGIN
    -- pickup_latitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'pickup_latitude') THEN
        ALTER TABLE delivery_assignments ADD COLUMN pickup_latitude DOUBLE PRECISION;
    END IF;
    
    -- pickup_longitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'pickup_longitude') THEN
        ALTER TABLE delivery_assignments ADD COLUMN pickup_longitude DOUBLE PRECISION;
    END IF;
    
    -- pickup_address
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'pickup_address') THEN
        ALTER TABLE delivery_assignments ADD COLUMN pickup_address TEXT;
    END IF;
    
    -- delivery_latitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_latitude') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_latitude DOUBLE PRECISION;
    END IF;
    
    -- delivery_longitude
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_longitude') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_longitude DOUBLE PRECISION;
    END IF;
    
    -- delivery_address
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'delivery_assignments' AND column_name = 'delivery_address') THEN
        ALTER TABLE delivery_assignments ADD COLUMN delivery_address TEXT;
    END IF;
END $$;

-- 3. Mettre à jour les delivery_assignments existants avec les coordonnées
UPDATE delivery_assignments da
SET 
    pickup_latitude = COALESCE(da.pickup_latitude, s.latitude),
    pickup_longitude = COALESCE(da.pickup_longitude, s.longitude),
    pickup_address = COALESCE(da.pickup_address, s.address),
    delivery_latitude = COALESCE(da.delivery_latitude, o.delivery_latitude),
    delivery_longitude = COALESCE(da.delivery_longitude, o.delivery_longitude),
    delivery_address = COALESCE(da.delivery_address, o.delivery_address)
FROM orders o
JOIN shops s ON o.shop_id = s.id
WHERE da.order_id = o.id
    AND (da.pickup_latitude IS NULL OR da.delivery_latitude IS NULL);

-- 4. Vérifier le résultat
SELECT 
    da.id,
    da.status,
    da.pickup_latitude,
    da.pickup_longitude,
    da.pickup_address,
    da.delivery_latitude,
    da.delivery_longitude,
    da.delivery_address,
    o.delivery_mode,
    s.name as shop_name,
    s.latitude as shop_lat,
    s.longitude as shop_lng
FROM delivery_assignments da
JOIN orders o ON da.order_id = o.id
LEFT JOIN shops s ON o.shop_id = s.id
ORDER BY da.created_at DESC;

-- 5. Si des commandes n'ont pas de coordonnées de livraison (delivery_latitude null dans orders)
-- C'est probablement parce que le client n'a pas partagé sa position
-- Vérifier les commandes sans coordonnées
SELECT 
    o.id as order_id,
    o.delivery_address,
    o.delivery_latitude,
    o.delivery_longitude,
    o.delivery_mode,
    u.email as customer_email
FROM orders o
LEFT JOIN auth.users u ON o.user_id = u.id
WHERE o.delivery_mode = 'aldi_delivery' 
    AND (o.delivery_latitude IS NULL OR o.delivery_longitude IS NULL);
