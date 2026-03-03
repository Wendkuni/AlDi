-- =============================================
-- Script pour ajouter les variantes de produits
-- Couleurs, Tailles, Pointures
-- =============================================

-- Ajouter les colonnes de variantes à la table products
ALTER TABLE products 
ADD COLUMN IF NOT EXISTS colors text[] DEFAULT '{}',
ADD COLUMN IF NOT EXISTS sizes text[] DEFAULT '{}',
ADD COLUMN IF NOT EXISTS shoes_sizes text[] DEFAULT '{}';

-- Créer des index pour améliorer les recherches par variantes
CREATE INDEX IF NOT EXISTS idx_products_colors ON products USING GIN (colors);
CREATE INDEX IF NOT EXISTS idx_products_sizes ON products USING GIN (sizes);
CREATE INDEX IF NOT EXISTS idx_products_shoes_sizes ON products USING GIN (shoes_sizes);

-- Commenter les colonnes
COMMENT ON COLUMN products.colors IS 'Liste des couleurs disponibles pour ce produit';
COMMENT ON COLUMN products.sizes IS 'Liste des tailles disponibles (XS, S, M, L, XL, XXL, etc.)';
COMMENT ON COLUMN products.shoes_sizes IS 'Liste des pointures disponibles (36, 37, 38, etc.)';

-- =============================================
-- Ajouter les colonnes de variantes sélectionnées à cart_items
-- =============================================

ALTER TABLE cart_items
ADD COLUMN IF NOT EXISTS selected_color text,
ADD COLUMN IF NOT EXISTS selected_size text,
ADD COLUMN IF NOT EXISTS selected_shoes_size text;

COMMENT ON COLUMN cart_items.selected_color IS 'Couleur sélectionnée par l''acheteur';
COMMENT ON COLUMN cart_items.selected_size IS 'Taille sélectionnée par l''acheteur';
COMMENT ON COLUMN cart_items.selected_shoes_size IS 'Pointure sélectionnée par l''acheteur';

-- =============================================
-- Créer la table order_items si elle n'existe pas
-- =============================================

CREATE TABLE IF NOT EXISTS order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  product_id UUID REFERENCES products(id) ON DELETE SET NULL,
  quantity INTEGER NOT NULL DEFAULT 1,
  price NUMERIC(10,2) NOT NULL,
  selected_color TEXT,
  selected_size TEXT,
  selected_shoes_size TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Index pour améliorer les performances
CREATE INDEX IF NOT EXISTS idx_order_items_order_id ON order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_order_items_product_id ON order_items(product_id);

-- RLS pour order_items
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;

-- Politique: Les utilisateurs peuvent voir les items de leurs commandes
DROP POLICY IF EXISTS "Users can view their order items" ON order_items;
CREATE POLICY "Users can view their order items" ON order_items 
FOR SELECT USING (
  EXISTS (
    SELECT 1 FROM orders 
    WHERE orders.id = order_items.order_id 
    AND (orders.customer_id = auth.uid() OR orders.vendor_id = auth.uid())
  )
);

-- Politique: Les utilisateurs peuvent créer des items pour leurs commandes
DROP POLICY IF EXISTS "Users can create order items" ON order_items;
CREATE POLICY "Users can create order items" ON order_items 
FOR INSERT WITH CHECK (
  EXISTS (
    SELECT 1 FROM orders 
    WHERE orders.id = order_items.order_id 
    AND orders.customer_id = auth.uid()
  )
);

-- Permissions
GRANT ALL ON order_items TO anon, authenticated, service_role;

-- Commenter les colonnes de variantes
COMMENT ON COLUMN order_items.selected_color IS 'Couleur sélectionnée lors de la commande';
COMMENT ON COLUMN order_items.selected_size IS 'Taille sélectionnée lors de la commande';
COMMENT ON COLUMN order_items.selected_shoes_size IS 'Pointure sélectionnée lors de la commande';

-- =============================================
-- Vérification
-- =============================================
-- SELECT column_name, data_type, column_default 
-- FROM information_schema.columns 
-- WHERE table_name = 'products' 
-- AND column_name IN ('colors', 'sizes', 'shoes_sizes');

-- SELECT column_name, data_type
-- FROM information_schema.columns 
-- WHERE table_name = 'cart_items' 
-- AND column_name IN ('selected_color', 'selected_size', 'selected_shoes_size');

-- SELECT column_name, data_type
-- FROM information_schema.columns 
-- WHERE table_name = 'order_items';
