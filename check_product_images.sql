-- ============================================
-- DIAGNOSTIC: Vérifier les images des produits
-- ============================================

-- 1. Voir tous les produits et leurs images
SELECT 
  id,
  name,
  image_urls,
  pg_typeof(image_urls) as type_of_images
FROM products
LIMIT 20;

-- 2. Compter les produits sans images
SELECT 
  COUNT(*) as total_products,
  COUNT(CASE WHEN image_urls IS NULL THEN 1 END) as without_images,
  COUNT(CASE WHEN image_urls IS NOT NULL THEN 1 END) as with_images
FROM products;

-- 3. Voir le format des image_urls (array ou texte?)
SELECT 
  id,
  name,
  image_urls,
  CASE 
    WHEN image_urls IS NULL THEN 'NULL'
    WHEN pg_typeof(image_urls)::text = 'text[]' THEN 'TEXT ARRAY'
    WHEN pg_typeof(image_urls)::text = 'jsonb' THEN 'JSONB'
    WHEN pg_typeof(image_urls)::text = 'json' THEN 'JSON'
    ELSE pg_typeof(image_urls)::text
  END as format
FROM products
WHERE image_urls IS NOT NULL
LIMIT 10;

-- ============================================
-- VÉRIFIER LE BUCKET STORAGE
-- ============================================

-- Voir si le bucket "products" existe
SELECT * FROM storage.buckets WHERE id = 'products';

-- Voir les fichiers dans le bucket products
SELECT 
  name,
  bucket_id,
  created_at,
  updated_at
FROM storage.objects 
WHERE bucket_id = 'products'
ORDER BY created_at DESC
LIMIT 20;

-- ============================================
-- FIX: Si les images sont stockées en texte au lieu d'array
-- ============================================

-- Vérifier si c'est un problème de format
-- Si image_urls est TEXT au lieu de TEXT[], il faut convertir

-- D'abord, voir la structure de la colonne
SELECT column_name, data_type, udt_name
FROM information_schema.columns
WHERE table_name = 'products' AND column_name = 'image_urls';

-- Si c'est TEXT au lieu de TEXT[], convertir:
-- ALTER TABLE products ALTER COLUMN image_urls TYPE text[] USING string_to_array(image_urls, ',');

-- ============================================
-- TEST: Créer un produit test avec image
-- ============================================

-- Remplacez YOUR_PROJECT_ID par votre ID de projet Supabase
-- INSERT INTO products (name, description, price, stock_quantity, vendor_id, image_urls, is_available)
-- VALUES (
--   'Produit Test Image',
--   'Produit pour tester les images',
--   1000,
--   10,
--   'VOTRE_VENDOR_ID',
--   ARRAY['https://YOUR_PROJECT_ID.supabase.co/storage/v1/object/public/products/test.jpg'],
--   true
-- );

-- ============================================
-- VÉRIFIER LES POLICIES RLS SUR PRODUCTS
-- ============================================

SELECT 
  policyname,
  cmd,
  qual,
  with_check
FROM pg_policies 
WHERE tablename = 'products';

-- S'assurer que les produits sont lisibles publiquement
-- CREATE POLICY "Products are viewable by everyone"
-- ON products FOR SELECT
-- USING (true);
