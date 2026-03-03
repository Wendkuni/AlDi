-- ============================================
-- YIIKA - GAMIFICATION & SOCIAL COMMERCE SETUP
-- ============================================
-- Fonctionnalités Pinduoduo:
-- 1. Ventes Flash (Flash Sales)
-- 2. Achat Groupé (Group Purchase)
-- 3. Check-in Quotidien (Daily Check-in)
-- 4. Système de Parrainage (Referral System)
-- 5. Points de Fidélité (Loyalty Points)
-- 6. Coupons
-- ============================================

-- ============================================
-- 1. TABLE: VENTES FLASH (Flash Sales)
-- ============================================

CREATE TABLE IF NOT EXISTS flash_sales (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES users(id),
    
    -- Prix
    original_price DECIMAL(10, 2) NOT NULL,
    flash_price DECIMAL(10, 2) NOT NULL,
    discount_percentage DECIMAL(5, 2) GENERATED ALWAYS AS (
        ROUND(((original_price - flash_price) / original_price) * 100, 2)
    ) STORED,
    
    -- Stock limité
    total_stock INTEGER NOT NULL DEFAULT 10,
    sold_count INTEGER NOT NULL DEFAULT 0,
    remaining_stock INTEGER GENERATED ALWAYS AS (total_stock - sold_count) STORED,
    
    -- Timing
    starts_at TIMESTAMP WITH TIME ZONE NOT NULL,
    ends_at TIMESTAMP WITH TIME ZONE NOT NULL,
    
    -- Statut
    status VARCHAR(20) DEFAULT 'scheduled' CHECK (status IN ('scheduled', 'active', 'ended', 'sold_out', 'cancelled')),
    
    -- Limites
    max_per_user INTEGER DEFAULT 1,
    min_order_amount DECIMAL(10, 2) DEFAULT 0,
    
    -- Métadonnées
    title VARCHAR(255),
    description TEXT,
    badge_text VARCHAR(50) DEFAULT 'FLASH',
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Index pour les ventes flash actives
CREATE INDEX IF NOT EXISTS idx_flash_sales_active ON flash_sales(status, starts_at, ends_at);
CREATE INDEX IF NOT EXISTS idx_flash_sales_product ON flash_sales(product_id);
CREATE INDEX IF NOT EXISTS idx_flash_sales_vendor ON flash_sales(vendor_id);

-- Fonction pour mettre à jour automatiquement le statut des ventes flash
CREATE OR REPLACE FUNCTION update_flash_sale_status()
RETURNS TRIGGER AS $$
BEGIN
    -- Mettre à jour le statut basé sur le temps et le stock
    IF NEW.remaining_stock <= 0 AND NEW.status = 'active' THEN
        NEW.status := 'sold_out';
    ELSIF NOW() >= NEW.ends_at AND NEW.status = 'active' THEN
        NEW.status := 'ended';
    ELSIF NOW() >= NEW.starts_at AND NOW() < NEW.ends_at AND NEW.status = 'scheduled' THEN
        NEW.status := 'active';
    END IF;
    
    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_flash_sale_status ON flash_sales;
CREATE TRIGGER trigger_flash_sale_status
    BEFORE UPDATE ON flash_sales
    FOR EACH ROW
    EXECUTE FUNCTION update_flash_sale_status();

-- Achats de ventes flash
CREATE TABLE IF NOT EXISTS flash_sale_purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    flash_sale_id UUID NOT NULL REFERENCES flash_sales(id),
    user_id UUID NOT NULL REFERENCES users(id),
    quantity INTEGER NOT NULL DEFAULT 1,
    order_id UUID REFERENCES orders(id),
    purchased_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    UNIQUE(flash_sale_id, user_id) -- Un achat par utilisateur par vente flash
);

-- ============================================
-- 2. TABLE: ACHAT GROUPÉ (Group Purchase)
-- ============================================

CREATE TABLE IF NOT EXISTS group_purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES users(id),
    creator_id UUID NOT NULL REFERENCES users(id),
    
    -- Prix par palier
    original_price DECIMAL(10, 2) NOT NULL,
    group_price_2 DECIMAL(10, 2) NOT NULL, -- Prix pour 2 personnes
    group_price_3 DECIMAL(10, 2), -- Prix pour 3 personnes
    group_price_5 DECIMAL(10, 2), -- Prix pour 5 personnes
    group_price_10 DECIMAL(10, 2), -- Prix pour 10 personnes
    
    -- Participation
    min_participants INTEGER NOT NULL DEFAULT 2,
    max_participants INTEGER DEFAULT 10,
    current_participants INTEGER NOT NULL DEFAULT 1,
    
    -- Timing
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    
    -- Statut
    status VARCHAR(20) DEFAULT 'open' CHECK (status IN ('open', 'success', 'failed', 'cancelled')),
    
    -- Code de partage unique
    share_code VARCHAR(10) UNIQUE NOT NULL,
    
    -- Métadonnées
    title VARCHAR(255),
    description TEXT,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Générer un code de partage unique
CREATE OR REPLACE FUNCTION generate_share_code()
RETURNS VARCHAR(10) AS $$
DECLARE
    chars VARCHAR(36) := 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    result VARCHAR(10) := '';
    i INTEGER;
BEGIN
    FOR i IN 1..8 LOOP
        result := result || substr(chars, floor(random() * 36 + 1)::int, 1);
    END LOOP;
    RETURN result;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour générer le code automatiquement
CREATE OR REPLACE FUNCTION set_share_code()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.share_code IS NULL THEN
        NEW.share_code := generate_share_code();
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_set_share_code ON group_purchases;
CREATE TRIGGER trigger_set_share_code
    BEFORE INSERT ON group_purchases
    FOR EACH ROW
    EXECUTE FUNCTION set_share_code();

-- Participants aux achats groupés
CREATE TABLE IF NOT EXISTS group_purchase_participants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_purchase_id UUID NOT NULL REFERENCES group_purchases(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    order_id UUID REFERENCES orders(id),
    payment_status VARCHAR(20) DEFAULT 'pending' CHECK (payment_status IN ('pending', 'paid', 'refunded')),
    
    UNIQUE(group_purchase_id, user_id) -- Un utilisateur ne peut rejoindre qu'une fois
);

-- Trigger pour mettre à jour le nombre de participants
CREATE OR REPLACE FUNCTION update_group_participant_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE group_purchases 
        SET current_participants = current_participants + 1,
            updated_at = NOW()
        WHERE id = NEW.group_purchase_id;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE group_purchases 
        SET current_participants = current_participants - 1,
            updated_at = NOW()
        WHERE id = OLD.group_purchase_id;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_group_participant_count ON group_purchase_participants;
CREATE TRIGGER trigger_group_participant_count
    AFTER INSERT OR DELETE ON group_purchase_participants
    FOR EACH ROW
    EXECUTE FUNCTION update_group_participant_count();

-- Index
CREATE INDEX IF NOT EXISTS idx_group_purchases_status ON group_purchases(status, expires_at);
CREATE INDEX IF NOT EXISTS idx_group_purchases_share_code ON group_purchases(share_code);
CREATE INDEX IF NOT EXISTS idx_group_purchases_product ON group_purchases(product_id);

-- ============================================
-- 3. TABLE: POINTS DE FIDÉLITÉ (User Points)
-- ============================================

CREATE TABLE IF NOT EXISTS user_points (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Solde de points
    total_points INTEGER NOT NULL DEFAULT 0,
    available_points INTEGER NOT NULL DEFAULT 0,
    used_points INTEGER NOT NULL DEFAULT 0,
    
    -- Niveau de fidélité
    loyalty_level VARCHAR(20) DEFAULT 'bronze' CHECK (loyalty_level IN ('bronze', 'silver', 'gold', 'platinum', 'diamond')),
    
    -- Statistiques
    total_checkins INTEGER NOT NULL DEFAULT 0,
    current_streak INTEGER NOT NULL DEFAULT 0,
    longest_streak INTEGER NOT NULL DEFAULT 0,
    last_checkin_date DATE,
    
    -- Statistiques parrainage
    total_referrals INTEGER NOT NULL DEFAULT 0,
    successful_referrals INTEGER NOT NULL DEFAULT 0,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    UNIQUE(user_id)
);

-- Historique des points
CREATE TABLE IF NOT EXISTS points_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    points INTEGER NOT NULL, -- Positif = gain, Négatif = dépense
    balance_after INTEGER NOT NULL,
    
    -- Type de transaction
    transaction_type VARCHAR(50) NOT NULL CHECK (transaction_type IN (
        'checkin', 'streak_bonus', 'referral_bonus', 'purchase_reward',
        'review_reward', 'share_reward', 'redeem', 'expired', 'admin_adjustment',
        'group_purchase_bonus', 'flash_sale_bonus', 'welcome_bonus'
    )),
    
    -- Référence optionnelle
    reference_id UUID,
    reference_type VARCHAR(50),
    
    description TEXT,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_points_history_user ON points_history(user_id, created_at DESC);

-- ============================================
-- 4. TABLE: COUPONS (Déplacé avant Referrals car référencé)
-- ============================================

CREATE TABLE IF NOT EXISTS coupons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    
    -- Code et type
    code VARCHAR(50) UNIQUE NOT NULL,
    coupon_type VARCHAR(20) NOT NULL CHECK (coupon_type IN ('percentage', 'fixed_amount', 'free_shipping', 'points_multiplier')),
    
    -- Valeur
    discount_value DECIMAL(10, 2) NOT NULL, -- Pourcentage ou montant fixe
    max_discount DECIMAL(10, 2), -- Plafond pour les pourcentages
    min_order_amount DECIMAL(10, 2) DEFAULT 0,
    
    -- Applicabilité
    vendor_id UUID REFERENCES users(id), -- NULL = tous les vendeurs
    category VARCHAR(100), -- NULL = toutes les catégories
    product_ids UUID[], -- NULL = tous les produits
    
    -- Limites
    total_uses INTEGER NOT NULL DEFAULT 0,
    max_total_uses INTEGER,
    max_uses_per_user INTEGER DEFAULT 1,
    
    -- Timing
    starts_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    expires_at TIMESTAMP WITH TIME ZONE,
    
    -- Statut
    is_active BOOLEAN DEFAULT TRUE,
    
    -- Métadonnées
    title VARCHAR(255) NOT NULL,
    description TEXT,
    terms TEXT,
    badge_color VARCHAR(7) DEFAULT '#FF6B00',
    
    created_by UUID REFERENCES users(id),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Utilisation des coupons
CREATE TABLE IF NOT EXISTS coupon_uses (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    coupon_id UUID NOT NULL REFERENCES coupons(id),
    user_id UUID NOT NULL REFERENCES users(id),
    order_id UUID REFERENCES orders(id),
    
    discount_applied DECIMAL(10, 2) NOT NULL,
    used_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_coupons_code ON coupons(code);
CREATE INDEX IF NOT EXISTS idx_coupons_active ON coupons(is_active, starts_at, expires_at);
CREATE INDEX IF NOT EXISTS idx_coupon_uses_user ON coupon_uses(user_id, coupon_id);

-- Coupons collectés par les utilisateurs
CREATE TABLE IF NOT EXISTS user_coupons (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    coupon_id UUID NOT NULL REFERENCES coupons(id) ON DELETE CASCADE,
    
    collected_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    used_at TIMESTAMP WITH TIME ZONE,
    is_used BOOLEAN DEFAULT FALSE,
    
    UNIQUE(user_id, coupon_id)
);

CREATE INDEX IF NOT EXISTS idx_user_coupons ON user_coupons(user_id, is_used);

-- ============================================
-- 5. TABLE: CHECK-IN QUOTIDIEN (Daily Checkin)
-- ============================================

CREATE TABLE IF NOT EXISTS daily_checkins (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    checkin_date DATE NOT NULL DEFAULT CURRENT_DATE,
    
    -- Points gagnés
    points_earned INTEGER NOT NULL DEFAULT 10,
    streak_bonus INTEGER DEFAULT 0,
    total_points INTEGER GENERATED ALWAYS AS (points_earned + COALESCE(streak_bonus, 0)) STORED,
    
    -- Info streak
    streak_day INTEGER NOT NULL DEFAULT 1,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    UNIQUE(user_id, checkin_date) -- Un check-in par jour par utilisateur
);

CREATE INDEX IF NOT EXISTS idx_checkins_user_date ON daily_checkins(user_id, checkin_date DESC);

-- Fonction pour effectuer un check-in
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
    
    -- Récupérer le dernier check-in et le streak actuel
    SELECT last_checkin_date, current_streak INTO v_last_checkin, v_current_streak
    FROM user_points WHERE user_id = p_user_id;
    
    -- Calculer le streak
    IF v_last_checkin IS NULL THEN
        v_streak := 1;
    ELSIF v_last_checkin = v_today - INTERVAL '1 day' THEN
        v_streak := COALESCE(v_current_streak, 0) + 1;
    ELSE
        v_streak := 1; -- Streak cassé
    END IF;
    
    -- Calculer les bonus de streak
    v_bonus := CASE
        WHEN v_streak >= 30 THEN 100
        WHEN v_streak >= 14 THEN 50
        WHEN v_streak >= 7 THEN 30
        WHEN v_streak >= 3 THEN 15
        ELSE 0
    END;
    
    -- Créer ou mettre à jour user_points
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
    
    -- Enregistrer dans l'historique des points
    INSERT INTO points_history (user_id, points, balance_after, transaction_type, description)
    SELECT p_user_id, v_points + v_bonus, available_points, 'checkin', 
           'Check-in jour ' || v_streak || CASE WHEN v_bonus > 0 THEN ' (+' || v_bonus || ' bonus streak)' ELSE '' END
    FROM user_points WHERE user_id = p_user_id;
    
    RETURN QUERY SELECT TRUE, v_points, v_bonus, v_streak, 
        ('Check-in réussi ! +' || (v_points + v_bonus) || ' points')::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- 6. TABLE: SYSTÈME DE PARRAINAGE (Referrals)
-- ============================================

CREATE TABLE IF NOT EXISTS referral_codes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    code VARCHAR(20) UNIQUE NOT NULL,
    
    -- Récompenses
    referrer_reward_points INTEGER DEFAULT 500,
    referee_reward_points INTEGER DEFAULT 200,
    referrer_reward_fcfa DECIMAL(10, 2) DEFAULT 0,
    referee_coupon_id UUID REFERENCES coupons(id),
    
    -- Statistiques
    total_uses INTEGER NOT NULL DEFAULT 0,
    successful_referrals INTEGER NOT NULL DEFAULT 0,
    
    -- Limites
    max_uses INTEGER DEFAULT 100,
    is_active BOOLEAN DEFAULT TRUE,
    
    expires_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    
    UNIQUE(user_id) -- Un code par utilisateur
);

-- Générer code de parrainage
CREATE OR REPLACE FUNCTION generate_referral_code(p_user_id UUID)
RETURNS VARCHAR(20) AS $$
DECLARE
    v_code VARCHAR(20);
    v_prefix VARCHAR(6);
BEGIN
    -- Créer un préfixe basé sur le début de l'ID utilisateur
    v_prefix := 'YIIKA-';
    v_code := v_prefix || UPPER(SUBSTRING(p_user_id::TEXT, 1, 6));
    RETURN v_code;
END;
$$ LANGUAGE plpgsql;

-- Historique des parrainages
CREATE TABLE IF NOT EXISTS referrals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    referrer_id UUID NOT NULL REFERENCES users(id),
    referee_id UUID NOT NULL REFERENCES users(id),
    referral_code_id UUID NOT NULL REFERENCES referral_codes(id),
    
    -- Statut
    status VARCHAR(20) DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'rewarded', 'cancelled')),
    
    -- Conditions de validation
    referee_first_purchase BOOLEAN DEFAULT FALSE,
    referee_first_purchase_date TIMESTAMP WITH TIME ZONE,
    referee_first_purchase_amount DECIMAL(10, 2),
    
    -- Récompenses distribuées
    referrer_points_awarded INTEGER DEFAULT 0,
    referee_points_awarded INTEGER DEFAULT 0,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    completed_at TIMESTAMP WITH TIME ZONE,
    
    UNIQUE(referee_id) -- Un utilisateur ne peut être parrainé qu'une fois
);

CREATE INDEX IF NOT EXISTS idx_referrals_referrer ON referrals(referrer_id, status);
CREATE INDEX IF NOT EXISTS idx_referral_codes_code ON referral_codes(code);

-- Fonction pour appliquer un code de parrainage lors de l'inscription
CREATE OR REPLACE FUNCTION apply_referral_code(p_referee_id UUID, p_code VARCHAR(20))
RETURNS TABLE(success BOOLEAN, message TEXT) AS $$
DECLARE
    v_referral_code RECORD;
    v_referrer_id UUID;
BEGIN
    -- Trouver le code de parrainage
    SELECT * INTO v_referral_code FROM referral_codes 
    WHERE code = UPPER(p_code) AND is_active = TRUE 
    AND (expires_at IS NULL OR expires_at > NOW())
    AND (max_uses IS NULL OR total_uses < max_uses);
    
    IF NOT FOUND THEN
        RETURN QUERY SELECT FALSE, 'Code de parrainage invalide ou expiré'::TEXT;
        RETURN;
    END IF;
    
    v_referrer_id := v_referral_code.user_id;
    
    -- Vérifier que l'utilisateur ne se parraine pas lui-même
    IF v_referrer_id = p_referee_id THEN
        RETURN QUERY SELECT FALSE, 'Vous ne pouvez pas utiliser votre propre code'::TEXT;
        RETURN;
    END IF;
    
    -- Vérifier que l'utilisateur n'a pas déjà été parrainé
    IF EXISTS (SELECT 1 FROM referrals WHERE referee_id = p_referee_id) THEN
        RETURN QUERY SELECT FALSE, 'Vous avez déjà été parrainé'::TEXT;
        RETURN;
    END IF;
    
    -- Créer le parrainage
    INSERT INTO referrals (referrer_id, referee_id, referral_code_id)
    VALUES (v_referrer_id, p_referee_id, v_referral_code.id);
    
    -- Mettre à jour le compteur
    UPDATE referral_codes SET total_uses = total_uses + 1 WHERE id = v_referral_code.id;
    
    -- Donner les points de bienvenue au filleul
    INSERT INTO user_points (user_id, total_points, available_points)
    VALUES (p_referee_id, v_referral_code.referee_reward_points, v_referral_code.referee_reward_points)
    ON CONFLICT (user_id) DO UPDATE SET
        total_points = user_points.total_points + v_referral_code.referee_reward_points,
        available_points = user_points.available_points + v_referral_code.referee_reward_points;
    
    -- Historique
    INSERT INTO points_history (user_id, points, balance_after, transaction_type, reference_id, description)
    SELECT p_referee_id, v_referral_code.referee_reward_points, available_points, 'welcome_bonus', v_referral_code.id,
           'Bonus de bienvenue - Code parrainage utilisé'
    FROM user_points WHERE user_id = p_referee_id;
    
    RETURN QUERY SELECT TRUE, ('Bienvenue ! Vous avez reçu ' || v_referral_code.referee_reward_points || ' points de bienvenue')::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Fonction pour récompenser le parrain après premier achat du filleul
CREATE OR REPLACE FUNCTION reward_referrer_on_purchase()
RETURNS TRIGGER AS $$
DECLARE
    v_referral RECORD;
    v_referral_code RECORD;
BEGIN
    -- Vérifier si c'est le premier achat de cet utilisateur
    IF (SELECT COUNT(*) FROM orders WHERE user_id = NEW.user_id AND status = 'completed') = 1 THEN
        -- Chercher le parrainage en attente
        SELECT r.*, rc.referrer_reward_points INTO v_referral
        FROM referrals r
        JOIN referral_codes rc ON r.referral_code_id = rc.id
        WHERE r.referee_id = NEW.user_id AND r.status = 'pending';
        
        IF FOUND THEN
            -- Mettre à jour le parrainage
            UPDATE referrals SET
                status = 'completed',
                referee_first_purchase = TRUE,
                referee_first_purchase_date = NOW(),
                referee_first_purchase_amount = NEW.total_amount,
                completed_at = NOW()
            WHERE id = v_referral.id;
            
            -- Récompenser le parrain
            UPDATE user_points SET
                total_points = total_points + v_referral.referrer_reward_points,
                available_points = available_points + v_referral.referrer_reward_points,
                successful_referrals = successful_referrals + 1,
                updated_at = NOW()
            WHERE user_id = v_referral.referrer_id;
            
            -- Mettre à jour le compteur du code
            UPDATE referral_codes SET successful_referrals = successful_referrals + 1
            WHERE id = v_referral.referral_code_id;
            
            -- Historique
            INSERT INTO points_history (user_id, points, balance_after, transaction_type, reference_id, description)
            SELECT v_referral.referrer_id, v_referral.referrer_reward_points, available_points, 'referral_bonus', v_referral.id,
                   'Bonus parrainage - Votre filleul a effectué son premier achat'
            FROM user_points WHERE user_id = v_referral.referrer_id;
        END IF;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- 7. POLITIQUES RLS
-- ============================================

-- Flash Sales
ALTER TABLE flash_sales ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view active flash sales" ON flash_sales;
CREATE POLICY "Anyone can view active flash sales" ON flash_sales
    FOR SELECT USING (status IN ('scheduled', 'active') OR vendor_id = auth.uid());

DROP POLICY IF EXISTS "Vendors can manage their flash sales" ON flash_sales;
CREATE POLICY "Vendors can manage their flash sales" ON flash_sales
    FOR ALL USING (vendor_id = auth.uid());

-- Group Purchases
ALTER TABLE group_purchases ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view open group purchases" ON group_purchases;
CREATE POLICY "Anyone can view open group purchases" ON group_purchases
    FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users can create group purchases" ON group_purchases;
CREATE POLICY "Users can create group purchases" ON group_purchases
    FOR INSERT WITH CHECK (auth.uid() = creator_id);

DROP POLICY IF EXISTS "Creators can manage their group purchases" ON group_purchases;
CREATE POLICY "Creators can manage their group purchases" ON group_purchases
    FOR UPDATE USING (creator_id = auth.uid() OR vendor_id = auth.uid());

-- Group Participants
ALTER TABLE group_purchase_participants ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view group participants" ON group_purchase_participants;
CREATE POLICY "Users can view group participants" ON group_purchase_participants
    FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users can join groups" ON group_purchase_participants;
CREATE POLICY "Users can join groups" ON group_purchase_participants
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage their participation" ON group_purchase_participants;
CREATE POLICY "Users can manage their participation" ON group_purchase_participants
    FOR UPDATE USING (user_id = auth.uid());

-- User Points
ALTER TABLE user_points ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own points" ON user_points;
CREATE POLICY "Users can view their own points" ON user_points
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can manage points" ON user_points;
CREATE POLICY "System can manage points" ON user_points
    FOR ALL USING (TRUE);

-- Points History
ALTER TABLE points_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their points history" ON points_history;
CREATE POLICY "Users can view their points history" ON points_history
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert points history" ON points_history;
CREATE POLICY "System can insert points history" ON points_history
    FOR INSERT WITH CHECK (TRUE);

-- Daily Checkins
ALTER TABLE daily_checkins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their checkins" ON daily_checkins;
CREATE POLICY "Users can view their checkins" ON daily_checkins
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "System can insert checkins" ON daily_checkins;
CREATE POLICY "System can insert checkins" ON daily_checkins
    FOR INSERT WITH CHECK (TRUE);

-- Referral Codes
ALTER TABLE referral_codes ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their referral code" ON referral_codes;
CREATE POLICY "Users can view their referral code" ON referral_codes
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can create their referral code" ON referral_codes;
CREATE POLICY "Users can create their referral code" ON referral_codes
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- Referrals
ALTER TABLE referrals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their referrals" ON referrals;
CREATE POLICY "Users can view their referrals" ON referrals
    FOR SELECT USING (auth.uid() = referrer_id OR auth.uid() = referee_id);

DROP POLICY IF EXISTS "System can insert referrals" ON referrals;
CREATE POLICY "System can insert referrals" ON referrals
    FOR INSERT WITH CHECK (TRUE);

-- Coupons
ALTER TABLE coupons ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view active coupons" ON coupons;
CREATE POLICY "Anyone can view active coupons" ON coupons
    FOR SELECT USING (is_active = TRUE AND starts_at <= NOW() AND (expires_at IS NULL OR expires_at > NOW()));

DROP POLICY IF EXISTS "Vendors can manage their coupons" ON coupons;
CREATE POLICY "Vendors can manage their coupons" ON coupons
    FOR ALL USING (vendor_id = auth.uid() OR created_by = auth.uid());

-- User Coupons
ALTER TABLE user_coupons ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their coupons" ON user_coupons;
CREATE POLICY "Users can view their coupons" ON user_coupons
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can collect coupons" ON user_coupons;
CREATE POLICY "Users can collect coupons" ON user_coupons
    FOR INSERT WITH CHECK (auth.uid() = user_id);

-- ============================================
-- 8. GRANTS
-- ============================================

GRANT SELECT ON flash_sales TO authenticated, anon;
GRANT INSERT, UPDATE, DELETE ON flash_sales TO authenticated;

GRANT SELECT ON flash_sale_purchases TO authenticated;
GRANT INSERT ON flash_sale_purchases TO authenticated;

GRANT SELECT ON group_purchases TO authenticated, anon;
GRANT INSERT, UPDATE ON group_purchases TO authenticated;

GRANT SELECT ON group_purchase_participants TO authenticated, anon;
GRANT INSERT, UPDATE ON group_purchase_participants TO authenticated;

GRANT SELECT, INSERT, UPDATE ON user_points TO authenticated;

GRANT SELECT, INSERT ON points_history TO authenticated;

GRANT SELECT, INSERT ON daily_checkins TO authenticated;

GRANT SELECT, INSERT ON referral_codes TO authenticated;

GRANT SELECT, INSERT, UPDATE ON referrals TO authenticated;

GRANT SELECT ON coupons TO authenticated, anon;
GRANT INSERT, UPDATE, DELETE ON coupons TO authenticated;

GRANT SELECT, INSERT, UPDATE ON user_coupons TO authenticated;

GRANT SELECT, INSERT ON coupon_uses TO authenticated;

-- ============================================
-- 9. DONNÉES DE DÉMONSTRATION (Optionnel)
-- ============================================

-- Insérer quelques coupons de bienvenue
INSERT INTO coupons (code, coupon_type, discount_value, max_discount, min_order_amount, title, description, max_total_uses)
VALUES 
    ('BIENVENUE', 'percentage', 10, 2000, 5000, 'Coupon Bienvenue', '-10% sur votre première commande (max 2000 FCFA)', 1000),
    ('YIIKA500', 'fixed_amount', 500, NULL, 3000, '500 FCFA Offerts', '-500 FCFA dès 3000 FCFA d''achat', 500),
    ('LIVRAISON', 'free_shipping', 100, NULL, 10000, 'Livraison Gratuite', 'Livraison offerte dès 10000 FCFA', 200)
ON CONFLICT (code) DO NOTHING;

-- ============================================
-- FIN DU SCRIPT
-- ============================================
-- 
-- INSTRUCTIONS:
-- 1. Exécutez ce script dans Supabase SQL Editor
-- 2. Vérifiez que toutes les tables sont créées
-- 3. Testez les fonctions: SELECT * FROM perform_daily_checkin('user-uuid');
-- ============================================
