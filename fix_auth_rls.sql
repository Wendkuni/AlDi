-- ============================================
-- FIX: Politiques RLS pour inscription/connexion
-- ============================================
-- Ce script corrige les problèmes de RLS qui bloquent
-- l'inscription et la connexion des utilisateurs.
-- 
-- EXÉCUTEZ CE SCRIPT DANS SUPABASE SQL EDITOR
-- ============================================

-- ============================================
-- 0. AJOUTER LES COLONNES MANQUANTES
-- ============================================

-- Ajouter la colonne is_banned si elle n'existe pas
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'users' AND column_name = 'is_banned'
    ) THEN
        ALTER TABLE users ADD COLUMN is_banned BOOLEAN DEFAULT FALSE;
        RAISE NOTICE 'Colonne is_banned ajoutée à users';
    END IF;
END $$;

-- ============================================
-- 1. CORRECTION TABLE users - POLITIQUES RLS
-- ============================================

-- Supprimer TOUTES les politiques existantes sur users
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'users'
    LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON users', pol.policyname);
        RAISE NOTICE 'Politique supprimée: %', pol.policyname;
    END LOOP;
END $$;

-- CRITIQUE: Politique pour permettre l'inscription
-- L'utilisateur peut créer son propre profil après s'être inscrit via Supabase Auth
CREATE POLICY "Users can insert their own profile" ON users
    FOR INSERT 
    WITH CHECK (auth.uid() = id);

-- Politique pour voir son propre profil
CREATE POLICY "Users can view their own profile" ON users
    FOR SELECT 
    USING (auth.uid() = id);

-- Politique pour voir les profils des vendeurs (pour afficher les boutiques)
CREATE POLICY "Users can view vendor profiles" ON users
    FOR SELECT 
    USING (user_type IN ('vendor', 'premium_vendor'));

-- Politique pour mettre à jour son propre profil
CREATE POLICY "Users can update their own profile" ON users
    FOR UPDATE 
    USING (auth.uid() = id);

-- ============================================
-- 2. VÉRIFIER QUE RLS EST BIEN ACTIVÉ
-- ============================================

-- Assurez-vous que RLS est activé
ALTER TABLE users ENABLE ROW LEVEL SECURITY;

-- ============================================
-- 3. ALTERNATIVE: Utiliser un Trigger pour créer l'utilisateur
-- ============================================
-- Cette approche est plus robuste car elle utilise SECURITY DEFINER
-- qui bypasse les politiques RLS

-- Fonction pour créer automatiquement un profil utilisateur
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.users (
        id,
        email,
        full_name,
        user_type,
        phone,
        is_active,
        created_at
    )
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', 'Nouvel Utilisateur'),
        COALESCE(NEW.raw_user_meta_data->>'user_type', 'customer'),
        NEW.raw_user_meta_data->>'phone',
        true,
        NOW()
    );
    RETURN NEW;
EXCEPTION
    WHEN unique_violation THEN
        -- L'utilisateur existe déjà, on ne fait rien
        RETURN NEW;
    WHEN OTHERS THEN
        -- Log l'erreur mais ne bloque pas la création du compte auth
        RAISE WARNING 'Erreur création profil utilisateur: %', SQLERRM;
        RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Supprimer le trigger existant s'il existe
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

-- Créer le trigger
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_user();

-- ============================================
-- 4. POLITIQUE POUR PERMETTRE LA LECTURE APRÈS CONNEXION
-- ============================================

-- Permettre aux utilisateurs authentifiés de voir tous les utilisateurs
-- (nécessaire pour les fonctionnalités de chat, voir les vendeurs, etc.)
DROP POLICY IF EXISTS "Authenticated users can view all users" ON users;
CREATE POLICY "Authenticated users can view all users" ON users
    FOR SELECT 
    TO authenticated
    USING (true);

-- ============================================
-- 5. CORRECTION TABLE vendors (si elle existe)
-- ============================================

-- Vérifier si la table vendors existe et corriger ses politiques
DO $$
BEGIN
    -- Supprimer les anciennes politiques
    DROP POLICY IF EXISTS "Vendors visibles par tous" ON vendors;
    DROP POLICY IF EXISTS "Créer profil vendeur" ON vendors;
    DROP POLICY IF EXISTS "Modifier son profil vendeur" ON vendors;
    
    -- Politique pour voir tous les vendeurs approuvés
    CREATE POLICY "Anyone can view approved vendors" ON vendors
        FOR SELECT 
        USING (is_approved = true OR auth.uid() = user_id);
    
    -- Politique pour créer son profil vendeur
    CREATE POLICY "Users can create their vendor profile" ON vendors
        FOR INSERT 
        WITH CHECK (auth.uid() = user_id);
    
    -- Politique pour modifier son profil vendeur
    CREATE POLICY "Users can update their vendor profile" ON vendors
        FOR UPDATE 
        USING (auth.uid() = user_id);
        
EXCEPTION
    WHEN undefined_table THEN
        RAISE NOTICE 'Table vendors n existe pas encore, politiques non créées';
END $$;

-- ============================================
-- 6. GRANT PERMISSIONS
-- ============================================

-- S'assurer que les utilisateurs authentifiés ont accès
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO anon;

-- Permissions sur la table users
GRANT SELECT, INSERT, UPDATE ON public.users TO authenticated;
GRANT SELECT ON public.users TO anon;

-- Permissions sur la table vendors (si elle existe)
DO $$
BEGIN
    GRANT SELECT, INSERT, UPDATE ON public.vendors TO authenticated;
    GRANT SELECT ON public.vendors TO anon;
EXCEPTION
    WHEN undefined_table THEN
        NULL;
END $$;

-- ============================================
-- 7. TEST DE VÉRIFICATION
-- ============================================

-- Vérifier que les politiques sont bien créées
SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies 
WHERE tablename = 'users'
ORDER BY policyname;

-- ============================================
-- 8. DÉSACTIVER LA CONFIRMATION EMAIL (OPTIONNEL)
-- ============================================
-- Pour les tests, vous pouvez désactiver la confirmation email
-- dans Supabase Dashboard → Authentication → Providers → Email
-- Décochez "Confirm email"

-- ============================================
-- 9. CORRIGER LES POLITIQUES POUR LES ADMINS
-- ============================================

-- Les admins doivent pouvoir gérer tous les utilisateurs
DO $$
BEGIN
    DROP POLICY IF EXISTS "Admins can manage all users" ON users;
    CREATE POLICY "Admins can manage all users" ON users
        FOR ALL
        USING (
            EXISTS (
                SELECT 1 FROM admins 
                WHERE admins.id = auth.uid() 
                AND admins.is_active = true
            )
        );
EXCEPTION
    WHEN undefined_table THEN
        RAISE NOTICE 'Table admins n existe pas encore';
END $$;

-- ============================================
-- INSTRUCTIONS:
-- ============================================
-- 1. Allez sur Supabase Dashboard → SQL Editor
-- 2. Copiez et collez ce script
-- 3. Exécutez-le
-- 4. Pour les tests, désactivez la confirmation email:
--    Authentication → Providers → Email → Décochez "Confirm email"
-- 5. Testez l'inscription et la connexion dans l'app
-- ============================================

-- ============================================
-- RÉSUMÉ DES PROBLÈMES CORRIGÉS:
-- ============================================
-- 1. ✅ Politique INSERT manquante sur table users
-- 2. ✅ Trigger automatique pour créer le profil utilisateur
-- 3. ✅ Colonne is_banned manquante
-- 4. ✅ Permissions GRANT pour authenticated/anon
-- 5. ✅ Politiques vendors corrigées
-- 6. ✅ Politique admin pour gérer les utilisateurs
-- ============================================
-- 4. Testez l'inscription et la connexion dans l'app
-- ============================================
