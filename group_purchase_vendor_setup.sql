-- =====================================================
-- ACHAT GROUPÉ - Configuration des paliers vendeur
-- =====================================================

-- Ajouter les colonnes d'achat groupé aux produits
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_purchase_enabled BOOLEAN DEFAULT FALSE;
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_discount_2 INTEGER DEFAULT NULL CHECK (group_discount_2 IS NULL OR (group_discount_2 >= 1 AND group_discount_2 <= 50));
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_discount_5 INTEGER DEFAULT NULL CHECK (group_discount_5 IS NULL OR (group_discount_5 >= 1 AND group_discount_5 <= 50));
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_discount_10 INTEGER DEFAULT NULL CHECK (group_discount_10 IS NULL OR (group_discount_10 >= 1 AND group_discount_10 <= 50));
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_auto_accept BOOLEAN DEFAULT TRUE;
ALTER TABLE products ADD COLUMN IF NOT EXISTS group_duration_hours INTEGER DEFAULT 24 CHECK (group_duration_hours IS NULL OR (group_duration_hours >= 1 AND group_duration_hours <= 168));

-- Commentaires pour documentation
COMMENT ON COLUMN products.group_purchase_enabled IS 'Indique si le produit accepte les achats groupés';
COMMENT ON COLUMN products.group_discount_2 IS 'Pourcentage de réduction pour 2 acheteurs (1-50%)';
COMMENT ON COLUMN products.group_discount_5 IS 'Pourcentage de réduction pour 5 acheteurs (1-50%)';
COMMENT ON COLUMN products.group_discount_10 IS 'Pourcentage de réduction pour 10 acheteurs (1-50%)';
COMMENT ON COLUMN products.group_auto_accept IS 'Acceptation automatique si le minimum est atteint';
COMMENT ON COLUMN products.group_duration_hours IS 'Durée du groupe en heures (1-168h, défaut 24h)';

-- Index pour rechercher les produits avec achat groupé activé
CREATE INDEX IF NOT EXISTS idx_products_group_purchase 
ON products(group_purchase_enabled) 
WHERE group_purchase_enabled = TRUE;

-- =====================================================
-- Ajouter colonne d'acceptation automatique aux groupes
-- =====================================================
ALTER TABLE group_purchases ADD COLUMN IF NOT EXISTS auto_accepted BOOLEAN DEFAULT FALSE;

COMMENT ON COLUMN group_purchases.auto_accepted IS 'Indique si le groupe a été accepté automatiquement';
