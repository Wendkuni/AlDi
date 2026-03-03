-- ============================================
-- YIIKA - Configuration du Storage pour les Publicités (Ads)
-- ============================================
-- Exécutez ce script dans Supabase SQL Editor
-- ============================================

-- ============================================
-- PARTIE 1: TABLE ADS - Politiques RLS
-- ============================================

-- Activer RLS sur la table ads si pas déjà fait
ALTER TABLE IF EXISTS public.ads ENABLE ROW LEVEL SECURITY;

-- Supprimer les anciennes politiques sur la table ads
DROP POLICY IF EXISTS "Anyone can view active ads" ON public.ads;
DROP POLICY IF EXISTS "Admins can view all ads" ON public.ads;
DROP POLICY IF EXISTS "Admins can create ads" ON public.ads;
DROP POLICY IF EXISTS "Admins can update ads table" ON public.ads;
DROP POLICY IF EXISTS "Admins can delete ads table" ON public.ads;

-- Politique: Tout le monde peut VOIR les publicités actives
CREATE POLICY "Anyone can view active ads"
ON public.ads FOR SELECT
USING (is_active = true AND starts_at <= NOW() AND ends_at >= NOW());

-- Politique: Les admins peuvent VOIR toutes les publicités
CREATE POLICY "Admins can view all ads"
ON public.ads FOR SELECT
USING (
  EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- Politique: Les admins peuvent CRÉER des publicités
CREATE POLICY "Admins can create ads"
ON public.ads FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- Politique: Les admins peuvent MODIFIER des publicités
CREATE POLICY "Admins can update ads table"
ON public.ads FOR UPDATE
USING (
  EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- Politique: Les admins peuvent SUPPRIMER des publicités
CREATE POLICY "Admins can delete ads table"
ON public.ads FOR DELETE
USING (
  EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- ============================================
-- PARTIE 2: STORAGE BUCKET ADS
-- ============================================

-- 1. Créer le bucket 'ads' s'il n'existe pas
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'ads',
  'ads',
  true,  -- Bucket public pour que les images soient accessibles
  5242880,  -- 5MB max
  ARRAY['image/jpeg', 'image/png', 'image/gif', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
  public = true,
  file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/gif', 'image/webp'];

-- 2. Supprimer les anciennes politiques
DROP POLICY IF EXISTS "Admins can upload ads" ON storage.objects;
DROP POLICY IF EXISTS "Admins can update ads" ON storage.objects;
DROP POLICY IF EXISTS "Admins can delete ads" ON storage.objects;
DROP POLICY IF EXISTS "Public can view ads" ON storage.objects;
DROP POLICY IF EXISTS "Anyone can view ads" ON storage.objects;

-- 3. Politique: Tout le monde peut VOIR les images de publicités (bucket public)
CREATE POLICY "Anyone can view ads"
ON storage.objects FOR SELECT
USING (bucket_id = 'ads');

-- 4. Politique: Les admins peuvent UPLOADER des images
CREATE POLICY "Admins can upload ads"
ON storage.objects FOR INSERT
WITH CHECK (
  bucket_id = 'ads'
  AND EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- 5. Politique: Les admins peuvent MODIFIER des images
CREATE POLICY "Admins can update ads"
ON storage.objects FOR UPDATE
USING (
  bucket_id = 'ads'
  AND EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- 6. Politique: Les admins peuvent SUPPRIMER des images
CREATE POLICY "Admins can delete ads"
ON storage.objects FOR DELETE
USING (
  bucket_id = 'ads'
  AND EXISTS (
    SELECT 1 FROM public.admins 
    WHERE id = auth.uid() AND is_active = true
  )
);

-- ============================================
-- Vérification
-- ============================================
SELECT 
  'Bucket ads créé: ' || CASE WHEN EXISTS (SELECT 1 FROM storage.buckets WHERE id = 'ads') THEN 'OUI ✅' ELSE 'NON ❌' END AS status;

-- Lister les politiques sur la table ads
SELECT policyname, cmd 
FROM pg_policies 
WHERE tablename = 'ads' AND schemaname = 'public';

-- Lister les politiques sur storage.objects
SELECT policyname, cmd 
FROM pg_policies 
WHERE tablename = 'objects' AND schemaname = 'storage' AND policyname LIKE '%ads%';

-- ============================================
-- FIN - Exécutez ce script dans Supabase SQL Editor
-- ============================================
