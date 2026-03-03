-- =====================================================
-- ROUE DE LA FORTUNE - Configuration des tables
-- =====================================================

-- Table pour l'historique des spins
CREATE TABLE IF NOT EXISTS spin_history (
    id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
    user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE NOT NULL,
    reward_type TEXT NOT NULL, -- 'points', 'coupon_percent', 'coupon_fixed', 'nothing'
    reward_value INTEGER DEFAULT 0,
    reward_label TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index pour récupérer rapidement les spins d'aujourd'hui
CREATE INDEX IF NOT EXISTS idx_spin_history_user_date 
ON spin_history(user_id, created_at);

-- Activer RLS
ALTER TABLE spin_history ENABLE ROW LEVEL SECURITY;

-- Politique: les utilisateurs voient uniquement leurs propres spins
DROP POLICY IF EXISTS "Users can view own spin history" ON spin_history;
CREATE POLICY "Users can view own spin history" ON spin_history
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can insert own spin history" ON spin_history;
CREATE POLICY "Users can insert own spin history" ON spin_history
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- =====================================================
-- Vérifier que les tables nécessaires existent
-- =====================================================

-- S'assurer que la colonne created_by existe dans coupons (pour les coupons générés par le système)
DO $$ 
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'coupons' AND column_name = 'created_by'
    ) THEN
        ALTER TABLE coupons ADD COLUMN created_by UUID REFERENCES auth.users(id);
    END IF;
END $$;

-- =====================================================
-- Accorder les permissions
-- =====================================================
GRANT ALL ON spin_history TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;
