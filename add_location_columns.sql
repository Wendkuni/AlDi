-- ============================================
-- Script pour ajouter les colonnes de localisation GPS
-- aux tables vendors et delivery_persons
-- ============================================

-- ===========================================
-- 1. AJOUT DES COLONNES À LA TABLE VENDORS
-- ===========================================

-- Localisation GPS de la boutique (non modifiable après création)
ALTER TABLE vendors 
ADD COLUMN IF NOT EXISTS shop_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS shop_longitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS shop_location_address TEXT;

-- Index pour les recherches géographiques
CREATE INDEX IF NOT EXISTS idx_vendors_location 
ON vendors(shop_latitude, shop_longitude);

-- Commentaires
COMMENT ON COLUMN vendors.shop_latitude IS 'Latitude GPS de la boutique - détectée automatiquement';
COMMENT ON COLUMN vendors.shop_longitude IS 'Longitude GPS de la boutique - détectée automatiquement';
COMMENT ON COLUMN vendors.shop_location_address IS 'Adresse textuelle correspondant aux coordonnées GPS';

-- ===========================================
-- 2. AJOUT DES COLONNES À LA TABLE DELIVERY_PERSONS
-- ===========================================

-- Position de base du livreur (domicile)
ALTER TABLE delivery_persons 
ADD COLUMN IF NOT EXISTS home_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS home_longitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS home_address TEXT;

-- Position actuelle du livreur (mise à jour en temps réel pendant les livraisons)
ALTER TABLE delivery_persons 
ADD COLUMN IF NOT EXISTS current_latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS current_longitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS location_updated_at TIMESTAMPTZ;

-- Index pour les recherches géographiques
CREATE INDEX IF NOT EXISTS idx_delivery_persons_home_location 
ON delivery_persons(home_latitude, home_longitude);

CREATE INDEX IF NOT EXISTS idx_delivery_persons_current_location 
ON delivery_persons(current_latitude, current_longitude);

-- Commentaires
COMMENT ON COLUMN delivery_persons.home_latitude IS 'Latitude GPS du domicile du livreur';
COMMENT ON COLUMN delivery_persons.home_longitude IS 'Longitude GPS du domicile du livreur';
COMMENT ON COLUMN delivery_persons.home_address IS 'Adresse textuelle du domicile';
COMMENT ON COLUMN delivery_persons.current_latitude IS 'Latitude GPS actuelle (pendant livraison)';
COMMENT ON COLUMN delivery_persons.current_longitude IS 'Longitude GPS actuelle (pendant livraison)';
COMMENT ON COLUMN delivery_persons.location_updated_at IS 'Dernière mise à jour de la position';

-- ===========================================
-- 3. TABLE POUR LE SUIVI DES LIVRAISONS EN TEMPS RÉEL
-- ===========================================

-- Supprimer l'ancienne table si elle existe (pour recréer avec la bonne structure)
DROP TABLE IF EXISTS delivery_tracking CASCADE;

CREATE TABLE delivery_tracking (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    delivery_person_id UUID NOT NULL REFERENCES delivery_persons(id) ON DELETE CASCADE,
    
    -- Coordonnées de la boutique
    shop_latitude DOUBLE PRECISION NOT NULL,
    shop_longitude DOUBLE PRECISION NOT NULL,
    shop_name TEXT,
    
    -- Coordonnées du client
    client_latitude DOUBLE PRECISION NOT NULL,
    client_longitude DOUBLE PRECISION NOT NULL,
    client_address TEXT,
    
    -- Position actuelle du livreur
    current_latitude DOUBLE PRECISION,
    current_longitude DOUBLE PRECISION,
    
    -- Statuts et timestamps
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'assigned', 'picking_up', 'delivering', 'delivered', 'cancelled')),
    assigned_at TIMESTAMPTZ,
    picked_up_at TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ,
    
    -- ETA et distance
    estimated_arrival TIMESTAMPTZ,
    distance_to_shop_km DOUBLE PRECISION,
    distance_to_client_km DOUBLE PRECISION,
    
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index pour les requêtes fréquentes
CREATE INDEX IF NOT EXISTS idx_delivery_tracking_order ON delivery_tracking(order_id);
CREATE INDEX IF NOT EXISTS idx_delivery_tracking_person ON delivery_tracking(delivery_person_id);
CREATE INDEX IF NOT EXISTS idx_delivery_tracking_status ON delivery_tracking(status);

-- ===========================================
-- 4. FONCTION POUR CALCULER LA DISTANCE ENTRE DEUX POINTS
-- ===========================================

CREATE OR REPLACE FUNCTION calculate_distance_km(
    lat1 DOUBLE PRECISION,
    lon1 DOUBLE PRECISION,
    lat2 DOUBLE PRECISION,
    lon2 DOUBLE PRECISION
) RETURNS DOUBLE PRECISION AS $$
DECLARE
    r DOUBLE PRECISION := 6371; -- Rayon de la Terre en km
    dlat DOUBLE PRECISION;
    dlon DOUBLE PRECISION;
    a DOUBLE PRECISION;
    c DOUBLE PRECISION;
BEGIN
    dlat := RADIANS(lat2 - lat1);
    dlon := RADIANS(lon2 - lon1);
    a := SIN(dlat/2) * SIN(dlat/2) + COS(RADIANS(lat1)) * COS(RADIANS(lat2)) * SIN(dlon/2) * SIN(dlon/2);
    c := 2 * ATAN2(SQRT(a), SQRT(1-a));
    RETURN r * c;
END;
$$ LANGUAGE plpgsql IMMUTABLE;

-- ===========================================
-- 5. FONCTION POUR TROUVER LES LIVREURS PROCHES
-- ===========================================

CREATE OR REPLACE FUNCTION find_nearby_delivery_persons(
    p_latitude DOUBLE PRECISION,
    p_longitude DOUBLE PRECISION,
    p_radius_km DOUBLE PRECISION DEFAULT 10,
    p_limit INT DEFAULT 10
) RETURNS TABLE (
    delivery_person_id UUID,
    full_name TEXT,
    phone TEXT,
    vehicle_type TEXT,
    distance_km DOUBLE PRECISION
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        dp.id,
        dp.full_name,
        dp.phone,
        dp.vehicle_type,
        calculate_distance_km(p_latitude, p_longitude, 
            COALESCE(dp.current_latitude, dp.home_latitude),
            COALESCE(dp.current_longitude, dp.home_longitude)
        ) as distance
    FROM delivery_persons dp
    WHERE dp.status = 'active'
      AND dp.is_available = true
      AND (dp.current_latitude IS NOT NULL OR dp.home_latitude IS NOT NULL)
    ORDER BY distance
    LIMIT p_limit;
END;
$$ LANGUAGE plpgsql;

-- ===========================================
-- 6. RLS POLICIES POUR DELIVERY_TRACKING
-- ===========================================

ALTER TABLE delivery_tracking ENABLE ROW LEVEL SECURITY;

-- Supprimer les anciennes politiques si elles existent
DROP POLICY IF EXISTS "Clients can view their delivery tracking" ON delivery_tracking;
DROP POLICY IF EXISTS "Vendors can view their shop delivery tracking" ON delivery_tracking;
DROP POLICY IF EXISTS "Delivery persons can view their tracking" ON delivery_tracking;
DROP POLICY IF EXISTS "Delivery persons can update their tracking" ON delivery_tracking;
DROP POLICY IF EXISTS "Admins full access delivery_tracking" ON delivery_tracking;
DROP POLICY IF EXISTS "System can insert delivery_tracking" ON delivery_tracking;

-- Le client peut voir le suivi de ses commandes
CREATE POLICY "Clients can view their delivery tracking"
ON delivery_tracking FOR SELECT
USING (
    EXISTS (
        SELECT 1 FROM orders o 
        WHERE o.id = delivery_tracking.order_id 
        AND o.customer_id = auth.uid()
    )
);

-- Le vendeur peut voir le suivi des commandes de sa boutique
CREATE POLICY "Vendors can view their shop delivery tracking"
ON delivery_tracking FOR SELECT
USING (
    EXISTS (
        SELECT 1 FROM orders o 
        WHERE o.id = delivery_tracking.order_id 
        AND o.shop_id IN (SELECT id FROM shops WHERE vendor_id = auth.uid())
    )
);

-- Le livreur peut voir ses propres livraisons
CREATE POLICY "Delivery persons can view their tracking"
ON delivery_tracking FOR SELECT
USING (
    delivery_person_id IN (
        SELECT id FROM delivery_persons WHERE user_id = auth.uid()
    )
);

-- Le livreur peut modifier ses propres livraisons
CREATE POLICY "Delivery persons can update their tracking"
ON delivery_tracking FOR UPDATE
USING (
    delivery_person_id IN (
        SELECT id FROM delivery_persons WHERE user_id = auth.uid()
    )
);

-- Admins ont acces total
CREATE POLICY "Admins full access delivery_tracking"
ON delivery_tracking FOR ALL
USING (
    EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
);

-- Permettre insertion par le systeme
CREATE POLICY "System can insert delivery_tracking"
ON delivery_tracking FOR INSERT
WITH CHECK (true);

-- ===========================================
-- 7. ACTIVER LE REALTIME POUR LE SUIVI
-- ===========================================

-- Ajouter à la publication realtime (ignorer si déjà présent)
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE delivery_tracking;
EXCEPTION
  WHEN duplicate_object THEN
    RAISE NOTICE 'Table delivery_tracking already in publication';
END $$;

-- ===========================================
-- 8. TRIGGER POUR METTRE À JOUR updated_at
-- ===========================================

CREATE OR REPLACE FUNCTION update_delivery_tracking_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Supprimer le trigger s'il existe deja
DROP TRIGGER IF EXISTS update_delivery_tracking_updated_at ON delivery_tracking;

CREATE TRIGGER update_delivery_tracking_updated_at
    BEFORE UPDATE ON delivery_tracking
    FOR EACH ROW
    EXECUTE FUNCTION update_delivery_tracking_timestamp();

-- ===========================================
-- 9. AJOUTER LES COLONNES GPS À LA TABLE SHOPS
-- ===========================================

ALTER TABLE shops 
ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION,
ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION;

CREATE INDEX IF NOT EXISTS idx_shops_location ON shops(latitude, longitude);

COMMENT ON COLUMN shops.latitude IS 'Latitude GPS de la boutique';
COMMENT ON COLUMN shops.longitude IS 'Longitude GPS de la boutique';

-- ===========================================
-- 10. VÉRIFICATION
-- ===========================================

-- Vérifier les colonnes ajoutées
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'vendors' 
AND column_name IN ('shop_latitude', 'shop_longitude', 'shop_location_address');

SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'delivery_persons' 
AND column_name IN ('home_latitude', 'home_longitude', 'current_latitude', 'current_longitude');

SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'shops' 
AND column_name IN ('latitude', 'longitude');

SELECT 'Setup completed successfully!' as message;
