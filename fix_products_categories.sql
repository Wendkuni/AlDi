-- ============================================
-- FIX: Ajouter relation products -> categories
-- ============================================
-- Ce script ajoute les clés étrangères pour lier
-- les produits aux catégories correctement
-- ============================================

-- 1. Ajouter les colonnes de clé étrangère
ALTER TABLE products 
ADD COLUMN IF NOT EXISTS category_id UUID REFERENCES categories(id),
ADD COLUMN IF NOT EXISTS subcategory_id UUID REFERENCES subcategories(id);

-- 2. Créer les index pour performance
CREATE INDEX IF NOT EXISTS idx_products_category_id ON products(category_id);
CREATE INDEX IF NOT EXISTS idx_products_subcategory_id ON products(subcategory_id);

-- 3. Migrer les données existantes (optionnel - si vous avez des produits)
-- Met à jour category_id basé sur le champ category TEXT existant
UPDATE products p
SET category_id = c.id
FROM categories c
WHERE p.category = c.name AND p.category_id IS NULL;

-- Met à jour subcategory_id basé sur le champ sub_category TEXT existant
UPDATE products p
SET subcategory_id = s.id
FROM subcategories s
WHERE p.sub_category = s.name AND p.subcategory_id IS NULL;

-- 4. (OPTIONNEL) Après vérification que la migration a fonctionné,
-- vous pouvez supprimer les anciennes colonnes TEXT
-- ALTER TABLE products DROP COLUMN category;
-- ALTER TABLE products DROP COLUMN sub_category;

-- ============================================
-- VERIFICATION
-- ============================================
-- Vérifier les produits avec leurs catégories
SELECT 
  p.id,
  p.name as product_name,
  p.category as old_category_text,
  c.name as category_name,
  s.name as subcategory_name
FROM products p
LEFT JOIN categories c ON p.category_id = c.id
LEFT JOIN subcategories s ON p.subcategory_id = s.id
LIMIT 10;
