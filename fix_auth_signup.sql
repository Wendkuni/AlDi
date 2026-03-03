-- ============================================
-- FIX: Trigger pour création automatique du profil utilisateur
-- ============================================
-- Ce script corrige le problème d'inscription en créant
-- automatiquement un profil dans la table 'users' quand
-- un utilisateur s'inscrit via Supabase Auth.
-- ============================================

-- 1. Créer la fonction qui gère les nouveaux utilisateurs
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.users (id, email, full_name, phone, user_type, created_at)
    VALUES (
        NEW.id,
        NEW.email,
        COALESCE(NEW.raw_user_meta_data->>'full_name', 'Utilisateur'),
        NEW.raw_user_meta_data->>'phone',
        COALESCE(NEW.raw_user_meta_data->>'user_type', 'customer'),
        NOW()
    );
    RETURN NEW;
EXCEPTION
    WHEN unique_violation THEN
        -- L'utilisateur existe déjà, ignorer
        RETURN NEW;
    WHEN OTHERS THEN
        -- Log l'erreur mais ne pas bloquer l'inscription
        RAISE WARNING 'Erreur lors de la création du profil utilisateur: %', SQLERRM;
        RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2. Créer le trigger sur auth.users
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 3. Ajouter une politique RLS pour permettre l'insertion système
-- (Le trigger s'exécute avec SECURITY DEFINER donc bypass RLS)

-- 4. Politique pour permettre aux utilisateurs de voir leur profil
DROP POLICY IF EXISTS "Users can view their own profile" ON users;
CREATE POLICY "Users can view their own profile" ON users
    FOR SELECT USING (auth.uid() = id);

-- 5. Politique pour permettre aux utilisateurs de mettre à jour leur profil
DROP POLICY IF EXISTS "Users can update their own profile" ON users;
CREATE POLICY "Users can update their own profile" ON users
    FOR UPDATE USING (auth.uid() = id);

-- 6. Politique pour permettre l'insertion via le trigger (service role)
DROP POLICY IF EXISTS "Service role can insert users" ON users;
CREATE POLICY "Service role can insert users" ON users
    FOR INSERT WITH CHECK (true);

-- 7. Politique pour permettre à tout le monde de voir les profils publics (pour les vendeurs)
DROP POLICY IF EXISTS "Anyone can view vendor profiles" ON users;
CREATE POLICY "Anyone can view vendor profiles" ON users
    FOR SELECT USING (user_type IN ('vendor', 'premium_vendor'));

-- 8. GRANT nécessaires
GRANT USAGE ON SCHEMA public TO anon, authenticated;
GRANT ALL ON public.users TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO anon, authenticated;

-- ============================================
-- VÉRIFICATION
-- ============================================
-- Après avoir exécuté ce script, testez l'inscription:
-- 1. Créez un compte via l'app
-- 2. Vérifiez dans Supabase Dashboard > Authentication que l'utilisateur est créé
-- 3. Vérifiez dans Supabase Dashboard > Table Editor > users que le profil est créé
-- ============================================
