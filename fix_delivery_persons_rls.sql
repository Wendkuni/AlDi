-- ============================================
-- FIX: Politiques RLS pour delivery_persons
-- ============================================

-- Supprimer toutes les policies existantes
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'delivery_persons' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON delivery_persons', pol.policyname);
    END LOOP;
END $$;

-- Livreurs peuvent voir leur propre profil
CREATE POLICY "dp_select_own" ON delivery_persons
    FOR SELECT USING (user_id = auth.uid());

-- Admins et autres peuvent voir les livreurs actifs (pour assignation)
CREATE POLICY "dp_select_active" ON delivery_persons
    FOR SELECT USING (status = 'active');

-- Livreurs peuvent mettre à jour leur propre profil
CREATE POLICY "dp_update_own" ON delivery_persons
    FOR UPDATE USING (user_id = auth.uid());

-- Permettre l'insertion (inscription livreur)
CREATE POLICY "dp_insert" ON delivery_persons
    FOR INSERT WITH CHECK (user_id = auth.uid());

-- Activer RLS
ALTER TABLE delivery_persons ENABLE ROW LEVEL SECURITY;

SELECT 'Policies delivery_persons corrigées!' as result;
