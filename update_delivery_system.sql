-- ============================================
-- SCRIPT: Mise à jour du système de livraison
-- Pour YiiKA - Marketplace Burkina Faso
-- ============================================

-- 1. Ajouter les colonnes pour le mode de livraison
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_mode VARCHAR(20) DEFAULT 'delivery';
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_latitude DECIMAL(10, 8);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_longitude DECIMAL(11, 8);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS notes TEXT;

-- 2. Ajouter un check constraint pour delivery_mode
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'orders_delivery_mode_check'
    ) THEN
        ALTER TABLE orders ADD CONSTRAINT orders_delivery_mode_check 
        CHECK (delivery_mode IN ('delivery', 'pickup'));
    END IF;
END $$;

-- 3. Mettre à jour les commandes existantes
UPDATE orders 
SET delivery_mode = 'delivery' 
WHERE delivery_mode IS NULL;

-- 4. Créer un index pour les requêtes par mode de livraison
CREATE INDEX IF NOT EXISTS idx_orders_delivery_mode ON orders(delivery_mode);

-- 5. Commentaires pour documentation
COMMENT ON COLUMN orders.delivery_mode IS 'Mode de récupération: delivery (livraison à domicile) ou pickup (retrait en boutique)';
COMMENT ON COLUMN orders.delivery_latitude IS 'Latitude de l''adresse de livraison (OpenStreetMap)';
COMMENT ON COLUMN orders.delivery_longitude IS 'Longitude de l''adresse de livraison (OpenStreetMap)';
COMMENT ON COLUMN orders.notes IS 'Notes du client (instructions de livraison ou horaires de retrait)';

-- ============================================
-- VÉRIFICATION
-- ============================================
-- Vérifier que les colonnes ont été ajoutées
SELECT column_name, data_type, column_default
FROM information_schema.columns 
WHERE table_name = 'orders' 
AND column_name IN ('delivery_mode', 'delivery_latitude', 'delivery_longitude', 'notes');
