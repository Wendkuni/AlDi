-- ============================================
-- YIIKA Marketplace - Migration Boutiques
-- ============================================
-- Architecture: Vendeur → Boutiques → Produits
-- Un vendeur peut avoir plusieurs boutiques
-- Chaque produit appartient à une seule boutique
-- ============================================

-- ============================================
-- 1. TABLE: shops (Boutiques)
-- ============================================
CREATE TABLE IF NOT EXISTS shops (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  vendor_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name VARCHAR(255) NOT NULL,
  slug VARCHAR(255) UNIQUE, -- URL-friendly name
  description TEXT,
  logo_url TEXT,
  cover_url TEXT,
  phone VARCHAR(20),
  address TEXT,
  city VARCHAR(100),
  
  -- Statistiques
  rating DECIMAL(2,1) DEFAULT 0,
  review_count INTEGER DEFAULT 0,
  total_sales INTEGER DEFAULT 0,
  follower_count INTEGER DEFAULT 0,
  
  -- Status
  is_active BOOLEAN DEFAULT TRUE,
  is_verified BOOLEAN DEFAULT FALSE,
  verified_at TIMESTAMPTZ,
  
  -- Timestamps
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index pour les recherches
CREATE INDEX IF NOT EXISTS idx_shops_vendor_id ON shops(vendor_id);
CREATE INDEX IF NOT EXISTS idx_shops_slug ON shops(slug);
CREATE INDEX IF NOT EXISTS idx_shops_is_active ON shops(is_active);
CREATE INDEX IF NOT EXISTS idx_shops_city ON shops(city);
CREATE INDEX IF NOT EXISTS idx_shops_rating ON shops(rating DESC);

-- ============================================
-- 2. Ajouter shop_id à la table products
-- ============================================
-- D'abord, ajouter la colonne (nullable pour migration)
ALTER TABLE products ADD COLUMN IF NOT EXISTS shop_id UUID REFERENCES shops(id) ON DELETE CASCADE;

-- Index pour les recherches par boutique
CREATE INDEX IF NOT EXISTS idx_products_shop_id ON products(shop_id);

-- ============================================
-- 3. TABLE: shop_followers (Abonnés boutique)
-- ============================================
CREATE TABLE IF NOT EXISTS shop_followers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(shop_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_shop_followers_shop_id ON shop_followers(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_followers_user_id ON shop_followers(user_id);

-- ============================================
-- 4. TABLE: shop_reviews (Avis sur boutiques)
-- ============================================
CREATE TABLE IF NOT EXISTS shop_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  shop_id UUID NOT NULL REFERENCES shops(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(shop_id, user_id) -- Un seul avis par utilisateur par boutique
);

CREATE INDEX IF NOT EXISTS idx_shop_reviews_shop_id ON shop_reviews(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_reviews_user_id ON shop_reviews(user_id);

-- ============================================
-- 5. Fonction pour générer un slug unique
-- ============================================
CREATE OR REPLACE FUNCTION generate_shop_slug(shop_name TEXT)
RETURNS TEXT AS $$
DECLARE
  base_slug TEXT;
  final_slug TEXT;
  counter INTEGER := 0;
BEGIN
  -- Convertir en minuscules et remplacer les espaces par des tirets
  base_slug := lower(regexp_replace(shop_name, '[^a-zA-Z0-9]+', '-', 'g'));
  base_slug := trim(both '-' from base_slug);
  
  final_slug := base_slug;
  
  -- Vérifier l'unicité
  WHILE EXISTS (SELECT 1 FROM shops WHERE slug = final_slug) LOOP
    counter := counter + 1;
    final_slug := base_slug || '-' || counter;
  END LOOP;
  
  RETURN final_slug;
END;
$$ LANGUAGE plpgsql;

-- ============================================
-- 6. Trigger pour générer le slug automatiquement
-- ============================================
CREATE OR REPLACE FUNCTION trigger_generate_shop_slug()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.slug IS NULL OR NEW.slug = '' THEN
    NEW.slug := generate_shop_slug(NEW.name);
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS shop_slug_trigger ON shops;
CREATE TRIGGER shop_slug_trigger
  BEFORE INSERT ON shops
  FOR EACH ROW
  EXECUTE FUNCTION trigger_generate_shop_slug();

-- ============================================
-- 7. Trigger pour mettre à jour les stats boutique
-- ============================================
CREATE OR REPLACE FUNCTION update_shop_rating()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' OR TG_OP = 'UPDATE' THEN
    UPDATE shops SET
      rating = (SELECT COALESCE(AVG(rating), 0) FROM shop_reviews WHERE shop_id = NEW.shop_id),
      review_count = (SELECT COUNT(*) FROM shop_reviews WHERE shop_id = NEW.shop_id),
      updated_at = NOW()
    WHERE id = NEW.shop_id;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE shops SET
      rating = (SELECT COALESCE(AVG(rating), 0) FROM shop_reviews WHERE shop_id = OLD.shop_id),
      review_count = (SELECT COUNT(*) FROM shop_reviews WHERE shop_id = OLD.shop_id),
      updated_at = NOW()
    WHERE id = OLD.shop_id;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS shop_rating_trigger ON shop_reviews;
CREATE TRIGGER shop_rating_trigger
  AFTER INSERT OR UPDATE OR DELETE ON shop_reviews
  FOR EACH ROW
  EXECUTE FUNCTION update_shop_rating();

-- ============================================
-- 8. Trigger pour compter les followers
-- ============================================
CREATE OR REPLACE FUNCTION update_shop_followers_count()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    UPDATE shops SET follower_count = follower_count + 1, updated_at = NOW()
    WHERE id = NEW.shop_id;
  ELSIF TG_OP = 'DELETE' THEN
    UPDATE shops SET follower_count = follower_count - 1, updated_at = NOW()
    WHERE id = OLD.shop_id;
  END IF;
  RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS shop_followers_count_trigger ON shop_followers;
CREATE TRIGGER shop_followers_count_trigger
  AFTER INSERT OR DELETE ON shop_followers
  FOR EACH ROW
  EXECUTE FUNCTION update_shop_followers_count();

-- ============================================
-- 9. RLS Policies pour shops
-- ============================================
ALTER TABLE shops ENABLE ROW LEVEL SECURITY;

-- Tout le monde peut voir les boutiques actives
CREATE POLICY "Shops are viewable by everyone"
  ON shops FOR SELECT
  USING (is_active = true);

-- Les vendeurs peuvent créer leurs boutiques
CREATE POLICY "Vendors can create their shops"
  ON shops FOR INSERT
  WITH CHECK (auth.uid() = vendor_id);

-- Les vendeurs peuvent modifier leurs boutiques
CREATE POLICY "Vendors can update their shops"
  ON shops FOR UPDATE
  USING (auth.uid() = vendor_id);

-- Les vendeurs peuvent supprimer leurs boutiques
CREATE POLICY "Vendors can delete their shops"
  ON shops FOR DELETE
  USING (auth.uid() = vendor_id);

-- ============================================
-- 10. RLS Policies pour shop_followers
-- ============================================
ALTER TABLE shop_followers ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Anyone can view followers count"
  ON shop_followers FOR SELECT
  USING (true);

CREATE POLICY "Users can follow shops"
  ON shop_followers FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can unfollow shops"
  ON shop_followers FOR DELETE
  USING (auth.uid() = user_id);

-- ============================================
-- 10. RLS Policies pour shop_reviews
-- ============================================
ALTER TABLE shop_reviews ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Anyone can view shop reviews"
  ON shop_reviews FOR SELECT
  USING (true);

CREATE POLICY "Authenticated users can create reviews"
  ON shop_reviews FOR INSERT
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own reviews"
  ON shop_reviews FOR UPDATE
  USING (auth.uid() = user_id);

CREATE POLICY "Users can delete their own reviews"
  ON shop_reviews FOR DELETE
  USING (auth.uid() = user_id);

-- ============================================
-- MIGRATION: Créer une boutique par défaut pour les vendeurs existants
-- ============================================
-- Cette requête crée une boutique pour chaque vendeur qui n'en a pas
-- et migre ses produits vers cette boutique
/*
INSERT INTO shops (vendor_id, name, description, logo_url, phone, address)
SELECT 
  v.user_id,
  v.shop_name,
  v.description,
  v.logo_url,
  v.phone,
  v.address
FROM vendors v
WHERE NOT EXISTS (SELECT 1 FROM shops s WHERE s.vendor_id = v.user_id);

-- Migrer les produits existants vers la boutique du vendeur
UPDATE products p
SET shop_id = (
  SELECT s.id FROM shops s WHERE s.vendor_id = p.vendor_id LIMIT 1
)
WHERE p.shop_id IS NULL;
*/

-- ============================================
-- FIN DE LA MIGRATION
-- ============================================
