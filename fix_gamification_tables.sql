-- =====================================================
-- FIX GAMIFICATION - Tables et Permissions
-- Exécuter ce script dans Supabase SQL Editor
-- =====================================================

-- 1. Créer la table user_points si elle n'existe pas
CREATE TABLE IF NOT EXISTS user_points (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE UNIQUE NOT NULL,
    total_points INTEGER DEFAULT 0,
    available_points INTEGER DEFAULT 0,
    used_points INTEGER DEFAULT 0,
    loyalty_level VARCHAR(20) DEFAULT 'bronze',
    total_checkins INTEGER DEFAULT 0,
    current_streak INTEGER DEFAULT 0,
    longest_streak INTEGER DEFAULT 0,
    last_checkin_date DATE,
    total_referrals INTEGER DEFAULT 0,
    successful_referrals INTEGER DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Créer la table points_history si elle n'existe pas
CREATE TABLE IF NOT EXISTS points_history (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    points INTEGER NOT NULL,
    balance_after INTEGER DEFAULT 0,
    transaction_type VARCHAR(50) NOT NULL,
    reference_id UUID,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 3. Créer la table spin_history si elle n'existe pas
CREATE TABLE IF NOT EXISTS spin_history (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    reward_type TEXT NOT NULL,
    reward_value INTEGER DEFAULT 0,
    reward_label TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Créer les index
CREATE INDEX IF NOT EXISTS idx_user_points_user_id ON user_points(user_id);
CREATE INDEX IF NOT EXISTS idx_points_history_user_id ON points_history(user_id);
CREATE INDEX IF NOT EXISTS idx_spin_history_user_date ON spin_history(user_id, created_at);

-- 5. Activer RLS
ALTER TABLE user_points ENABLE ROW LEVEL SECURITY;
ALTER TABLE points_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE spin_history ENABLE ROW LEVEL SECURITY;

-- 6. Supprimer les anciennes policies
DROP POLICY IF EXISTS "Users can view own points" ON user_points;
DROP POLICY IF EXISTS "Users can insert own points" ON user_points;
DROP POLICY IF EXISTS "Users can update own points" ON user_points;
DROP POLICY IF EXISTS "Users can view their own points" ON user_points;
DROP POLICY IF EXISTS "System can manage points" ON user_points;

DROP POLICY IF EXISTS "Users can view own history" ON points_history;
DROP POLICY IF EXISTS "Users can insert own history" ON points_history;

DROP POLICY IF EXISTS "Users can view own spin history" ON spin_history;
DROP POLICY IF EXISTS "Users can insert own spin history" ON spin_history;

-- 7. Créer les nouvelles policies pour user_points
CREATE POLICY "user_points_select" ON user_points
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "user_points_insert" ON user_points
    FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "user_points_update" ON user_points
    FOR UPDATE USING (auth.uid() = user_id);

-- 8. Créer les policies pour points_history
CREATE POLICY "points_history_select" ON points_history
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "points_history_insert" ON points_history
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- 9. Créer les policies pour spin_history
CREATE POLICY "spin_history_select" ON spin_history
    FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "spin_history_insert" ON spin_history
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- 10. Accorder les permissions
GRANT ALL ON user_points TO authenticated;
GRANT ALL ON points_history TO authenticated;
GRANT ALL ON spin_history TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- 11. Vérification - Afficher les tables créées
SELECT 
    table_name,
    (SELECT COUNT(*) FROM information_schema.columns WHERE table_name = t.table_name) as columns_count
FROM information_schema.tables t
WHERE table_schema = 'public' 
AND table_name IN ('user_points', 'points_history', 'spin_history');

-- Message de confirmation
DO $$
BEGIN
    RAISE NOTICE '✅ Tables gamification créées/mises à jour avec succès!';
    RAISE NOTICE '   - user_points';
    RAISE NOTICE '   - points_history';
    RAISE NOTICE '   - spin_history';
END $$;
