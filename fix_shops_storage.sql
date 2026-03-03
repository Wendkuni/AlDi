-- ================================================================
-- Configuration du bucket Storage "shops" pour les images de boutiques
-- À exécuter dans Supabase SQL Editor
-- ================================================================

-- 1. VÉRIFIER SI LE BUCKET EXISTE
-- Allez dans Storage > Buckets dans le dashboard Supabase
-- Si le bucket "shops" n'existe pas, créez-le manuellement:
-- - Nom: shops
-- - Public: OUI (coché)

-- 2. SUPPRIMER LES ANCIENNES POLICIES (si elles existent)
DROP POLICY IF EXISTS "Public shop images read" ON storage.objects;
DROP POLICY IF EXISTS "Vendors can upload shop images" ON storage.objects;
DROP POLICY IF EXISTS "Vendors can update shop images" ON storage.objects;
DROP POLICY IF EXISTS "Vendors can delete shop images" ON storage.objects;

-- 3. CRÉER LES POLICIES POUR LE BUCKET "shops"

-- Lecture publique - tout le monde peut voir les images
CREATE POLICY "Public shop images read"
ON storage.objects FOR SELECT
USING (bucket_id = 'shops');

-- Upload - les utilisateurs authentifiés peuvent uploader
CREATE POLICY "Vendors can upload shop images"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'shops');

-- Mise à jour - les utilisateurs authentifiés peuvent modifier
CREATE POLICY "Vendors can update shop images"
ON storage.objects FOR UPDATE
TO authenticated
USING (bucket_id = 'shops');

-- Suppression - les utilisateurs authentifiés peuvent supprimer
CREATE POLICY "Vendors can delete shop images"
ON storage.objects FOR DELETE
TO authenticated
USING (bucket_id = 'shops');

-- 4. VÉRIFICATION - Lister les policies du bucket
-- Note: Pour INSERT, la condition est dans 'with_check', pas 'qual'
SELECT 
    policyname,
    permissive,
    roles,
    cmd,
    qual as "USING condition",
    with_check as "WITH CHECK condition"
FROM pg_policies 
WHERE tablename = 'objects' 
AND schemaname = 'storage'
AND policyname LIKE '%shop%';

-- ================================================================
-- INSTRUCTIONS MANUELLES:
-- ================================================================
-- 1. Allez dans Supabase Dashboard > Storage
-- 2. Cliquez sur "New Bucket" si "shops" n'existe pas
-- 3. Nom: shops
-- 4. IMPORTANT: Cochez "Public bucket"
-- 5. Cliquez sur "Create bucket"
-- 6. Puis exécutez ce script SQL pour les policies
-- ================================================================
