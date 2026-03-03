-- ============================================
-- YIIKA Marketplace - Configuration Supabase
-- ============================================
-- Exécutez ce script dans l'éditeur SQL de Supabase
-- ============================================

-- ============================================
-- 1. CRÉER LES TABLES
-- ============================================

-- Table des utilisateurs
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  email TEXT UNIQUE NOT NULL,
  phone TEXT,
  full_name TEXT NOT NULL,
  user_type TEXT NOT NULL DEFAULT 'customer',
  avatar_url TEXT,
  address TEXT,
  city TEXT,
  region TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  is_active BOOLEAN DEFAULT TRUE,
  metadata JSONB,
  
  CONSTRAINT user_type_check CHECK (user_type IN ('customer', 'vendor', 'premium_vendor'))
);

-- Table des produits
CREATE TABLE products (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  price NUMERIC(10,2) NOT NULL CHECK (price >= 0),
  category TEXT NOT NULL,
  sub_category TEXT,
  image_urls TEXT[] DEFAULT ARRAY[]::TEXT[],
  variants JSONB DEFAULT '[]'::JSONB,
  stock_quantity INTEGER NOT NULL DEFAULT 0 CHECK (stock_quantity >= 0),
  is_available BOOLEAN DEFAULT TRUE,
  discount NUMERIC(5,2) DEFAULT 0 CHECK (discount >= 0 AND discount <= 100),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  view_count INTEGER DEFAULT 0,
  rating NUMERIC(2,1) CHECK (rating >= 0 AND rating <= 5),
  review_count INTEGER DEFAULT 0,
  metadata JSONB
);

-- Table des commandes
CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  customer_id UUID REFERENCES users(id) ON DELETE CASCADE,
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  items JSONB NOT NULL,
  total_amount NUMERIC(10,2) NOT NULL CHECK (total_amount >= 0),
  status TEXT NOT NULL DEFAULT 'pending',
  payment_method TEXT NOT NULL,
  payment_transaction_id TEXT,
  is_paid BOOLEAN DEFAULT FALSE,
  delivery_type TEXT NOT NULL,
  delivery_address TEXT,
  delivery_point_id UUID,
  tracking_number TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  delivered_at TIMESTAMP WITH TIME ZONE,
  metadata JSONB,
  
  CONSTRAINT order_status_check CHECK (status IN ('pending', 'confirmed', 'shipped', 'delivered', 'cancelled')),
  CONSTRAINT delivery_type_check CHECK (delivery_type IN ('direct', 'pickup_point'))
);

-- Table des paiements
CREATE TABLE payments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  amount NUMERIC(10,2) NOT NULL CHECK (amount >= 0),
  payment_method TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  transaction_id TEXT,
  phone_number TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  completed_at TIMESTAMP WITH TIME ZONE,
  metadata JSONB,
  
  CONSTRAINT payment_status_check CHECK (status IN ('pending', 'completed', 'failed'))
);

-- Table des catégories
CREATE TABLE categories (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL UNIQUE,
  description TEXT,
  icon_url TEXT,
  parent_id UUID REFERENCES categories(id),
  display_order INTEGER DEFAULT 0,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table des sous-catégories
CREATE TABLE subcategories (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  category_id UUID REFERENCES categories(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT,
  display_order INTEGER DEFAULT 0,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  
  UNIQUE(category_id, name)
);

-- Table des points de livraison
CREATE TABLE delivery_points (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL,
  address TEXT NOT NULL,
  city TEXT NOT NULL,
  region TEXT,
  latitude NUMERIC(10,8),
  longitude NUMERIC(11,8),
  phone TEXT,
  opening_hours JSONB,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table des avis produits
CREATE TABLE product_reviews (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id UUID REFERENCES products(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  
  UNIQUE(product_id, user_id)
);

-- Table pour les lives streaming
CREATE TABLE live_streams (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  description TEXT,
  thumbnail_url TEXT,
  stream_url TEXT,
  is_live BOOLEAN DEFAULT FALSE,
  viewer_count INTEGER DEFAULT 0,
  started_at TIMESTAMP WITH TIME ZONE,
  ended_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table pour les shorts vidéo
CREATE TABLE shorts (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id) ON DELETE SET NULL,
  title TEXT NOT NULL,
  description TEXT,
  video_url TEXT NOT NULL,
  thumbnail_url TEXT,
  duration INTEGER, -- en secondes
  view_count INTEGER DEFAULT 0,
  like_count INTEGER DEFAULT 0,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table du panier
CREATE TABLE cart_items (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id) ON DELETE CASCADE,
  quantity INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
  selected_variants JSONB,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  
  UNIQUE(user_id, product_id)
);

-- ============================================
-- 2. CRÉER LES INDEX
-- ============================================

-- Indexes pour améliorer les performances
CREATE INDEX idx_products_vendor ON products(vendor_id);
CREATE INDEX idx_products_category ON products(category);
CREATE INDEX idx_products_available ON products(is_available) WHERE is_available = TRUE;
CREATE INDEX idx_products_created ON products(created_at DESC);

CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_vendor ON orders(vendor_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_created ON orders(created_at DESC);

CREATE INDEX idx_payments_order ON payments(order_id);
CREATE INDEX idx_payments_user ON payments(user_id);
CREATE INDEX idx_payments_status ON payments(status);

CREATE INDEX idx_cart_user ON cart_items(user_id);
CREATE INDEX idx_reviews_product ON product_reviews(product_id);
CREATE INDEX idx_reviews_user ON product_reviews(user_id);

CREATE INDEX idx_categories_parent ON categories(parent_id);
CREATE INDEX idx_subcategories_category ON subcategories(category_id);

-- Index de recherche full-text pour les produits
CREATE INDEX idx_products_search ON products 
  USING gin(to_tsvector('french', name || ' ' || description));

-- ============================================
-- 3. CRÉER LES FONCTIONS ET TRIGGERS
-- ============================================

-- Fonction pour mettre à jour updated_at automatiquement
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Triggers pour updated_at
CREATE TRIGGER update_users_updated_at BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_products_updated_at BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_orders_updated_at BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_cart_updated_at BEFORE UPDATE ON cart_items
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- Fonction pour mettre à jour le rating d'un produit
CREATE OR REPLACE FUNCTION update_product_rating()
RETURNS TRIGGER AS $$
BEGIN
    UPDATE products
    SET 
        rating = (SELECT AVG(rating) FROM product_reviews WHERE product_id = NEW.product_id),
        review_count = (SELECT COUNT(*) FROM product_reviews WHERE product_id = NEW.product_id)
    WHERE id = NEW.product_id;
    
    RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_product_rating_trigger
    AFTER INSERT OR UPDATE OR DELETE ON product_reviews
    FOR EACH ROW EXECUTE FUNCTION update_product_rating();

-- ============================================
-- 4. CONFIGURER ROW LEVEL SECURITY (RLS)
-- ============================================

-- Activer RLS sur toutes les tables
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE cart_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE product_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE live_streams ENABLE ROW LEVEL SECURITY;
ALTER TABLE shorts ENABLE ROW LEVEL SECURITY;

-- Politiques pour users
CREATE POLICY "Users can view their own profile" ON users
    FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can view vendor profiles" ON users
    FOR SELECT USING (user_type IN ('vendor', 'premium_vendor'));

CREATE POLICY "Users can update their own profile" ON users
    FOR UPDATE USING (auth.uid() = id);

-- Politiques pour products
CREATE POLICY "Anyone can view available products" ON products
    FOR SELECT USING (is_available = TRUE);

CREATE POLICY "Vendors can view their own products" ON products
    FOR SELECT USING (auth.uid() = vendor_id);

CREATE POLICY "Vendors can insert products" ON products
    FOR INSERT WITH CHECK (auth.uid() = vendor_id);

CREATE POLICY "Vendors can update their own products" ON products
    FOR UPDATE USING (auth.uid() = vendor_id);

CREATE POLICY "Vendors can delete their own products" ON products
    FOR DELETE USING (auth.uid() = vendor_id);

-- Politiques pour orders
CREATE POLICY "Users can view their own orders" ON orders
    FOR SELECT USING (auth.uid() = customer_id OR auth.uid() = vendor_id);

CREATE POLICY "Customers can create orders" ON orders
    FOR INSERT WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Vendors can update their orders" ON orders
    FOR UPDATE USING (auth.uid() = vendor_id);

-- Politiques pour payments
CREATE POLICY "Users can view their own payments" ON payments
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "System can create payments" ON payments
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Politiques pour cart_items
CREATE POLICY "Users can manage their own cart" ON cart_items
    FOR ALL USING (auth.uid() = user_id);

-- Politiques pour product_reviews
CREATE POLICY "Anyone can view reviews" ON product_reviews
    FOR SELECT USING (TRUE);

CREATE POLICY "Users can create reviews" ON product_reviews
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update their own reviews" ON product_reviews
    FOR UPDATE USING (auth.uid() = user_id);

-- Politiques pour live_streams
CREATE POLICY "Anyone can view live streams" ON live_streams
    FOR SELECT USING (is_live = TRUE);

CREATE POLICY "Vendors can manage their streams" ON live_streams
    FOR ALL USING (auth.uid() = vendor_id);

-- Politiques pour shorts
CREATE POLICY "Anyone can view active shorts" ON shorts
    FOR SELECT USING (is_active = TRUE);

CREATE POLICY "Vendors can manage their shorts" ON shorts
    FOR ALL USING (auth.uid() = vendor_id);

-- Les catégories, sous-catégories et points de livraison sont publics
ALTER TABLE categories DISABLE ROW LEVEL SECURITY;
ALTER TABLE subcategories DISABLE ROW LEVEL SECURITY;
ALTER TABLE delivery_points DISABLE ROW LEVEL SECURITY;

-- ============================================
-- 5. INSÉRER DES DONNÉES DE TEST
-- ============================================

-- Catégories principales
INSERT INTO categories (name, description, display_order) VALUES
  ('Vestimentaire', 'Vêtements, chaussures, accessoires de mode', 1),
  ('Cuisine', 'Ustensiles, ingrédients, électroménager de cuisine', 2),
  ('Électronique', 'Téléphones, ordinateurs, accessoires électroniques', 3),
  ('Maison & Jardin', 'Meubles, décoration, outils de jardinage', 4),
  ('Sport & Loisirs', 'Équipements sportifs, jeux et loisirs', 5),
  ('Santé & Beauté', 'Cosmétiques, produits d''hygiène, bien-être', 6),
  ('Automobile', 'Pièces auto, accessoires véhicules', 7),
  ('Services', 'Services professionnels et personnels', 8);

-- Sous-catégories pour Vestimentaire
INSERT INTO subcategories (category_id, name, display_order)
SELECT id, 'Habits', 1 FROM categories WHERE name = 'Vestimentaire'
UNION ALL
SELECT id, 'Chaussures', 2 FROM categories WHERE name = 'Vestimentaire'
UNION ALL
SELECT id, 'Chapeaux', 3 FROM categories WHERE name = 'Vestimentaire'
UNION ALL
SELECT id, 'Accessoires', 4 FROM categories WHERE name = 'Vestimentaire';

-- Sous-catégories pour Cuisine
INSERT INTO subcategories (category_id, name, display_order)
SELECT id, 'Outillage', 1 FROM categories WHERE name = 'Cuisine'
UNION ALL
SELECT id, 'Denrées alimentaires', 2 FROM categories WHERE name = 'Cuisine'
UNION ALL
SELECT id, 'Préservatifs', 3 FROM categories WHERE name = 'Cuisine';

-- Points de livraison à Ouagadougou
INSERT INTO delivery_points (name, address, city, region, latitude, longitude, phone) VALUES
  ('Point YIIKA Centre-Ville', 'Avenue Kwame Nkrumah', 'Ouagadougou', 'Centre', 12.371428, -1.519660, '+226 XX XX XX XX'),
  ('Point YIIKA Ouaga 2000', 'Boulevard de l''Indépendance', 'Ouagadougou', 'Kadiogo', 12.351585, -1.511722, '+226 XX XX XX XX'),
  ('Point YIIKA Gounghin', 'Secteur 11', 'Ouagadougou', 'Kadiogo', 12.361234, -1.502345, '+226 XX XX XX XX');

-- ============================================
-- Configuration terminée !
-- N'oubliez pas d'exécuter new_features_setup.sql
-- pour les nouvelles fonctionnalités (notifications, chat, reviews)
-- ============================================
