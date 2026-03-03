-- ============================================
-- FIX: Créer le bucket de stockage pour les vendeurs
-- ============================================
-- Exécutez ce script dans Supabase SQL Editor si l'upload échoue

-- Créer le bucket s'il n'existe pas
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'vendor-documents',
  'vendor-documents',
  true,
  5242880, -- 5MB max
  ARRAY['image/jpeg', 'image/png', 'image/gif', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 5242880;

-- Politique pour permettre l'upload aux utilisateurs authentifiés
CREATE POLICY "Authenticated users can upload vendor documents" 
ON storage.objects FOR INSERT 
TO authenticated 
WITH CHECK (bucket_id = 'vendor-documents');

-- Politique pour permettre la lecture publique
CREATE POLICY "Public can view vendor documents" 
ON storage.objects FOR SELECT 
TO public 
USING (bucket_id = 'vendor-documents');

-- Politique pour permettre la suppression par le propriétaire
CREATE POLICY "Users can delete their own vendor documents" 
ON storage.objects FOR DELETE 
TO authenticated 
USING (bucket_id = 'vendor-documents' AND auth.uid()::text = (storage.foldername(name))[1]);
