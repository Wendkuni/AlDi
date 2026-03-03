-- ============================================
-- YIIKA - CHECK-IN QUOTIDIEN UNIQUEMENT
-- Script minimal pour activer le check-in
-- ============================================

-- 1. Table des points utilisateur
CREATE TABLE IF NOT EXISTS user_points (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    total_points INTEGER NOT NULL DEFAULT 0,
    available_points INTEGER NOT NULL DEFAULT 0,
    used_points INTEGER NOT NULL DEFAULT 0,
    loyalty_level VARCHAR(20) DEFAULT 'bronze',
    total_checkins INTEGER NOT NULL DEFAULT 0,
    current_streak INTEGER NOT NULL DEFAULT 0,
    longest_streak INTEGER NOT NULL DEFAULT 0,
    last_checkin_date DATE,
    total_referrals INTEGER NOT NULL DEFAULT 0,
    successful_referrals INTEGER NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id)
);

-- 2. Table historique des points
CREATE TABLE IF NOT EXISTS points_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    points INTEGER NOT NULL,
    balance_after INTEGER NOT NULL,
    transaction_type VARCHAR(50) NOT NULL,
    reference_id UUID,
    reference_type VARCHAR(50),
    description TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 3. Table des check-ins quotidiens
CREATE TABLE IF NOT EXISTS daily_checkins (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    checkin_date DATE NOT NULL DEFAULT CURRENT_DATE,
    points_earned INTEGER NOT NULL DEFAULT 10,
    streak_bonus INTEGER DEFAULT 0,
    streak_day INTEGER NOT NULL DEFAULT 1,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(user_id, checkin_date)
);

-- 4. Index
CREATE INDEX IF NOT EXISTS idx_points_history_user ON points_history(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_checkins_user_date ON daily_checkins(user_id, checkin_date DESC);

-- 5. Fonction de check-in
CREATE OR REPLACE FUNCTION perform_daily_checkin(p_user_id UUID)
RETURNS TABLE(
    success BOOLEAN,
    points_earned INTEGER,
    streak_bonus INTEGER,
    current_streak INTEGER,
    message TEXT
) AS $$
DECLARE
    v_last_checkin DATE;
    v_current_streak INTEGER;
    v_points INTEGER := 10;
    v_bonus INTEGER := 0;
    v_streak INTEGER := 1;
    v_today DATE := CURRENT_DATE;
BEGIN
    -- Vérifier si déjà check-in aujourd'hui
    IF EXISTS (SELECT 1 FROM daily_checkins WHERE user_id = p_user_id AND checkin_date = v_today) THEN
        RETURN QUERY SELECT FALSE, 0, 0, 0, 'Vous avez déjà fait votre check-in aujourd''hui'::TEXT;
        RETURN;
    END IF;
    
    -- Récupérer le dernier check-in
    SELECT last_checkin_date, user_points.current_streak INTO v_last_checkin, v_current_streak
    FROM user_points WHERE user_id = p_user_id;
    
    -- Calculer le streak
    IF v_last_checkin IS NULL THEN
        v_streak := 1;
    ELSIF v_last_checkin = v_today - INTERVAL '1 day' THEN
        v_streak := COALESCE(v_current_streak, 0) + 1;
    ELSE
        v_streak := 1;
    END IF;
    
    -- Bonus de streak
    v_bonus := CASE
        WHEN v_streak >= 30 THEN 100
        WHEN v_streak >= 14 THEN 50
        WHEN v_streak >= 7 THEN 30
        WHEN v_streak >= 3 THEN 15
        ELSE 0
    END;
    
    -- Créer/mettre à jour user_points
    INSERT INTO user_points (user_id, total_points, available_points, total_checkins, current_streak, longest_streak, last_checkin_date)
    VALUES (p_user_id, v_points + v_bonus, v_points + v_bonus, 1, v_streak, v_streak, v_today)
    ON CONFLICT (user_id) DO UPDATE SET
        total_points = user_points.total_points + v_points + v_bonus,
        available_points = user_points.available_points + v_points + v_bonus,
        total_checkins = user_points.total_checkins + 1,
        current_streak = v_streak,
        longest_streak = GREATEST(user_points.longest_streak, v_streak),
        last_checkin_date = v_today,
        updated_at = NOW();
    
    -- Enregistrer le check-in
    INSERT INTO daily_checkins (user_id, checkin_date, points_earned, streak_bonus, streak_day)
    VALUES (p_user_id, v_today, v_points, v_bonus, v_streak);
    
    -- Historique
    INSERT INTO points_history (user_id, points, balance_after, transaction_type, description)
    SELECT p_user_id, v_points + v_bonus, available_points, 'checkin', 
           'Check-in jour ' || v_streak || CASE WHEN v_bonus > 0 THEN ' (+' || v_bonus || ' bonus)' ELSE '' END
    FROM user_points WHERE user_id = p_user_id;
    
    RETURN QUERY SELECT TRUE, v_points, v_bonus, v_streak, 
        ('Check-in réussi ! +' || (v_points + v_bonus) || ' points')::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 6. Politiques RLS
ALTER TABLE user_points ENABLE ROW LEVEL SECURITY;
ALTER TABLE points_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_checkins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view own points" ON user_points;
CREATE POLICY "Users can view own points" ON user_points FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can manage points" ON user_points;
CREATE POLICY "System can manage points" ON user_points FOR ALL USING (TRUE);

DROP POLICY IF EXISTS "Users can view history" ON points_history;
CREATE POLICY "Users can view history" ON points_history FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert history" ON points_history;
CREATE POLICY "System can insert history" ON points_history FOR INSERT WITH CHECK (TRUE);

DROP POLICY IF EXISTS "Users can view checkins" ON daily_checkins;
CREATE POLICY "Users can view checkins" ON daily_checkins FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert checkins" ON daily_checkins;
CREATE POLICY "System can insert checkins" ON daily_checkins FOR INSERT WITH CHECK (TRUE);

-- 7. Permissions
GRANT SELECT, INSERT, UPDATE ON user_points TO authenticated;
GRANT SELECT, INSERT ON points_history TO authenticated;
GRANT SELECT, INSERT ON daily_checkins TO authenticated;

-- ============================================
-- TERMINÉ !
-- Testez avec: SELECT * FROM perform_daily_checkin('votre-user-id');
-- ============================================
