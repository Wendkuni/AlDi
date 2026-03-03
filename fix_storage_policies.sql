-- ============================================
-- FIX: Policies pour le bucket "products"
-- ============================================
-- EXÉCUTEZ CES COMMANDES DANS SQL Editor de Supabase
-- ============================================

-- ============================================
-- ÉTAPE 1: Vérifier que le bucket existe
-- ============================================
-- Allez dans Supabase Dashboard > Storage
-- Si le bucket "products" n'existe pas, créez-le:
-- - Cliquez sur "New bucket"
-- - Nom: products
-- - Public bucket: COCHÉ (important!)
-- - Cliquez sur "Save"

-- ============================================
-- ÉTAPE 2: Supprimer les anciennes policies
-- ============================================
-- Allez dans Storage > products > Policies
-- Supprimez toutes les policies existantes

-- ============================================
-- ÉTAPE 3: Créer les nouvelles policies
-- Dans Storage > products > Policies > New Policy
-- ============================================

/*
POLICY 1: "Tout le monde peut voir les images" (SELECT)
- Policy name: Public read access
- Allowed operation: SELECT
- Target roles: Leave default (public)
- WITH CHECK expression: true
- USING expression: true

OU via SQL dans SQL Editor:
*/

-- Policy pour lecture publique
CREATE POLICY "Public read access"
ON storage.objects FOR SELECT
USING (bucket_id = 'products');

/*
POLICY 2: "Les vendeurs peuvent uploader" (INSERT)
- Policy name: Vendors can upload
- Allowed operation: INSERT
- Target roles: authenticated
- WITH CHECK expression: bucket_id = 'products'

OU via SQL:
*/

-- Policy pour upload par utilisateurs authentifiés
CREATE POLICY "Authenticated users can upload"
ON storage.objects FOR INSERT
WITH CHECK (
  bucket_id = 'products' 
  AND auth.role() = 'authenticated'
);

/*
POLICY 3: "Les vendeurs peuvent modifier leurs images" (UPDATE)
*/

CREATE POLICY "Users can update own images"
ON storage.objects FOR UPDATE
USING (
  bucket_id = 'products' 
  AND auth.uid()::text = (storage.foldername(name))[1]
)
WITH CHECK (
  bucket_id = 'products'
);

/*
POLICY 4: "Les vendeurs peuvent supprimer leurs images" (DELETE)
*/

CREATE POLICY "Users can delete own images"
ON storage.objects FOR DELETE
USING (
  bucket_id = 'products' 
  AND auth.uid()::text = (storage.foldername(name))[1]
);

-- ============================================
-- ALTERNATIVE SIMPLIFIÉE: Policies permissives
-- ============================================
-- Si les policies ci-dessus ne fonctionnent pas,
-- essayez ces policies plus permissives:

-- Supprimer les anciennes
DROP POLICY IF EXISTS "Public read access" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload" ON storage.objects;
DROP POLICY IF EXISTS "Users can update own images" ON storage.objects;
DROP POLICY IF EXISTS "Users can delete own images" ON storage.objects;

-- Créer des policies simples et permissives
CREATE POLICY "products_public_select"
ON storage.objects FOR SELECT
USING (bucket_id = 'products');

CREATE POLICY "products_auth_insert"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'products');

CREATE POLICY "products_auth_update"
ON storage.objects FOR UPDATE
TO authenticated
USING (bucket_id = 'products');

CREATE POLICY "products_auth_delete"
ON storage.objects FOR DELETE
TO authenticated
USING (bucket_id = 'products');

-- ============================================
-- VÉRIFICATION
-- ============================================
-- Vérifiez les policies via pg_policies:
SELECT policyname, tablename, cmd, qual 
FROM pg_policies 
WHERE schemaname = 'storage' AND tablename = 'objects';

-- Vérifiez le bucket:
SELECT * FROM storage.buckets WHERE id = 'products';

-- ============================================
-- NOTES IMPORTANTES
-- ============================================
/*
1. Le bucket DOIT être "Public" pour que getPublicUrl() fonctionne
   
2. Si vous voyez "Bucket not found", le bucket n'existe pas
   → Créez-le via l'interface Storage

3. Si vous voyez "not authorized" ou erreur 403:
   → Les policies ne sont pas correctes
   → Vérifiez que l'utilisateur est bien authentifié
   
4. Pour tester manuellement:
   a. Allez dans Storage > products
   b. Cliquez sur "Upload files"
   c. Uploadez une image test
   d. Si ça échoue, c'est un problème de policy
   
5. Le nom du fichier dans le code utilise maintenant le format:
   ${userId}_${timestamp}_${index}.jpg
   Cela aide à identifier qui a uploadé l'image
*/
