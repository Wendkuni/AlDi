-- ============================================
-- FIX COMPLET: Inscription utilisateur ALDI
-- ============================================
-- Ce script résout TOUS les problèmes d'inscription
-- Exécutez-le dans Supabase Dashboard > SQL Editor
-- ============================================

-- 1. S'assurer que l'extension UUID est activée
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 2. Créer la table users si elle n'existe pas
CREATE TABLE IF NOT EXISTS public.users (
  id UUID PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  phone TEXT,
  full_name TEXT NOT NULL DEFAULT 'Utilisateur',
  user_type TEXT NOT NULL DEFAULT 'customer',
  avatar_url TEXT,
  address TEXT,
  city TEXT,
  region TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  is_active BOOLEAN DEFAULT TRUE,
  metadata JSONB,
  
  CONSTRAINT user_type_check CHECK (user_type IN ('customer', 'vendor', 'premium_vendor', 'delivery', 'admin'))
);

-- 3. Activer RLS sur la table users
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

-- 4. Supprimer les anciennes politiques si elles existent
DROP POLICY IF EXISTS "Users can view their own profile" ON public.users;
DROP POLICY IF EXISTS "Users can update their own profile" ON public.users;
DROP POLICY IF EXISTS "Service role can insert users" ON public.users;
DROP POLICY IF EXISTS "Anyone can view vendor profiles" ON public.users;
DROP POLICY IF EXISTS "Allow insert for authenticated users" ON public.users;
DROP POLICY IF EXISTS "Allow public insert" ON public.users;

-- 5. Créer les nouvelles politiques RLS
-- Permettre à tout le monde de lire (pour les profils vendeurs)
CREATE POLICY "Public read access" ON public.users
  FOR SELECT USING (true);

-- Permettre aux utilisateurs de modifier leur propre profil
CREATE POLICY "Users can update own profile" ON public.users
  FOR UPDATE USING (auth.uid() = id);

-- Permettre l'insertion (pour le trigger)
CREATE POLICY "Enable insert for all" ON public.users
  FOR INSERT WITH CHECK (true);

-- 6. Supprimer l'ancien trigger s'il existe
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP FUNCTION IF EXISTS public.handle_new_user();

-- 7. Créer la nouvelle fonction de gestion des utilisateurs
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
SECURITY DEFINER
SET search_path = public
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO public.users (id, email, full_name, phone, user_type, created_at)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'full_name', 'Utilisateur'),
    NEW.raw_user_meta_data->>'phone',
    COALESCE(NEW.raw_user_meta_data->>'user_type', 'customer'),
    NOW()
  )
  ON CONFLICT (id) DO UPDATE SET
    email = EXCLUDED.email,
    full_name = COALESCE(EXCLUDED.full_name, users.full_name),
    phone = COALESCE(EXCLUDED.phone, users.phone),
    updated_at = NOW();
  
  RETURN NEW;
EXCEPTION
  WHEN OTHERS THEN
    -- Ne pas bloquer l'inscription en cas d'erreur
    RAISE WARNING 'handle_new_user error: %', SQLERRM;
    RETURN NEW;
END;
$$;

-- 8. Créer le trigger
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 9. Donner les permissions nécessaires
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON public.users TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO anon, authenticated, service_role;

-- 10. Créer les profils pour les utilisateurs auth existants qui n'ont pas de profil
INSERT INTO public.users (id, email, full_name, user_type, created_at)
SELECT 
  au.id,
  au.email,
  COALESCE(au.raw_user_meta_data->>'full_name', 'Utilisateur'),
  COALESCE(au.raw_user_meta_data->>'user_type', 'customer'),
  au.created_at
FROM auth.users au
LEFT JOIN public.users pu ON au.id = pu.id
WHERE pu.id IS NULL
ON CONFLICT (id) DO NOTHING;

-- ============================================
-- VÉRIFICATION
-- ============================================
-- Vérifier que le trigger existe
SELECT 
  trigger_name, 
  event_manipulation, 
  action_statement 
FROM information_schema.triggers 
WHERE trigger_name = 'on_auth_user_created';

-- Vérifier le nombre d'utilisateurs
SELECT COUNT(*) as total_users FROM public.users;
SELECT COUNT(*) as total_auth_users FROM auth.users;

-- ============================================
-- TEST MANUEL (optionnel)
-- ============================================
-- Après avoir exécuté ce script, testez l'inscription dans l'app.
-- Si ça ne marche toujours pas, vérifiez:
-- 1. Authentication > Providers > Email > "Confirm email" est DÉSACTIVÉ
-- 2. Il n'y a pas d'erreur dans les logs Supabase
-- ============================================
