-- =====================================================
-- FIX: Table group_purchases et politiques RLS
-- =====================================================

-- 1. S'assurer que la table existe avec les bonnes colonnes
CREATE TABLE IF NOT EXISTS group_purchases (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    vendor_id UUID NOT NULL REFERENCES users(id),
    creator_id UUID NOT NULL REFERENCES users(id),
    
    -- Prix par palier
    original_price DECIMAL(10, 2) NOT NULL,
    group_price_2 DECIMAL(10, 2) NOT NULL,
    group_price_3 DECIMAL(10, 2),
    group_price_5 DECIMAL(10, 2),
    group_price_10 DECIMAL(10, 2),
    
    -- Participation
    min_participants INTEGER NOT NULL DEFAULT 2,
    max_participants INTEGER DEFAULT 10,
    current_participants INTEGER NOT NULL DEFAULT 1,
    
    -- Timing
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    
    -- Statut
    status VARCHAR(20) DEFAULT 'open' CHECK (status IN ('open', 'success', 'failed', 'cancelled')),
    
    -- Code de partage unique (peut être NULL initialement, sera généré par trigger)
    share_code VARCHAR(10) UNIQUE,
    
    -- Métadonnées
    title VARCHAR(255),
    description TEXT,
    
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- 2. Fonction pour générer un code de partage unique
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

-- 3. Trigger pour générer le code automatiquement
CREATE OR REPLACE FUNCTION set_share_code()
RETURNS TRIGGER AS $$
DECLARE
    new_code VARCHAR(10);
    code_exists BOOLEAN;
BEGIN
    IF NEW.share_code IS NULL OR NEW.share_code = '' THEN
        LOOP
            new_code := generate_share_code();
            SELECT EXISTS(SELECT 1 FROM group_purchases WHERE share_code = new_code) INTO code_exists;
            EXIT WHEN NOT code_exists;
        END LOOP;
        NEW.share_code := new_code;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_set_share_code ON group_purchases;
CREATE TRIGGER trigger_set_share_code
    BEFORE INSERT ON group_purchases
    FOR EACH ROW
    EXECUTE FUNCTION set_share_code();

-- 4. Table des participants
CREATE TABLE IF NOT EXISTS group_purchase_participants (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    group_purchase_id UUID NOT NULL REFERENCES group_purchases(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id),
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    order_id UUID REFERENCES orders(id),
    payment_status VARCHAR(20) DEFAULT 'pending' CHECK (payment_status IN ('pending', 'paid', 'refunded')),
    
    UNIQUE(group_purchase_id, user_id)
);

-- 5. Trigger pour mettre à jour le nombre de participants
CREATE OR REPLACE FUNCTION update_group_participant_count()
RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        UPDATE group_purchases 
        SET current_participants = (
            SELECT COUNT(*) FROM group_purchase_participants 
            WHERE group_purchase_id = NEW.group_purchase_id
        )
        WHERE id = NEW.group_purchase_id;
    ELSIF TG_OP = 'DELETE' THEN
        UPDATE group_purchases 
        SET current_participants = (
            SELECT COUNT(*) FROM group_purchase_participants 
            WHERE group_purchase_id = OLD.group_purchase_id
        )
        WHERE id = OLD.group_purchase_id;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_update_participant_count ON group_purchase_participants;
CREATE TRIGGER trigger_update_participant_count
    AFTER INSERT OR DELETE ON group_purchase_participants
    FOR EACH ROW
    EXECUTE FUNCTION update_group_participant_count();

-- 6. Activer RLS
ALTER TABLE group_purchases ENABLE ROW LEVEL SECURITY;
ALTER TABLE group_purchase_participants ENABLE ROW LEVEL SECURITY;

-- 7. Politiques RLS pour group_purchases
DROP POLICY IF EXISTS "Anyone can view open group purchases" ON group_purchases;
CREATE POLICY "Anyone can view open group purchases" ON group_purchases
    FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users can create group purchases" ON group_purchases;
CREATE POLICY "Users can create group purchases" ON group_purchases
    FOR INSERT WITH CHECK (auth.uid() = creator_id);

DROP POLICY IF EXISTS "Creators can manage their group purchases" ON group_purchases;
CREATE POLICY "Creators can manage their group purchases" ON group_purchases
    FOR UPDATE USING (creator_id = auth.uid() OR vendor_id = auth.uid());

DROP POLICY IF EXISTS "Creators can delete their group purchases" ON group_purchases;
CREATE POLICY "Creators can delete their group purchases" ON group_purchases
    FOR DELETE USING (creator_id = auth.uid());

-- 8. Politiques RLS pour group_purchase_participants
DROP POLICY IF EXISTS "Users can view group participants" ON group_purchase_participants;
CREATE POLICY "Users can view group participants" ON group_purchase_participants
    FOR SELECT USING (TRUE);

DROP POLICY IF EXISTS "Users can join groups" ON group_purchase_participants;
CREATE POLICY "Users can join groups" ON group_purchase_participants
    FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage their participation" ON group_purchase_participants;
CREATE POLICY "Users can manage their participation" ON group_purchase_participants
    FOR UPDATE USING (user_id = auth.uid());

DROP POLICY IF EXISTS "Users can leave groups" ON group_purchase_participants;
CREATE POLICY "Users can leave groups" ON group_purchase_participants
    FOR DELETE USING (user_id = auth.uid());

-- 9. Index pour améliorer les performances
CREATE INDEX IF NOT EXISTS idx_group_purchases_status ON group_purchases(status);
CREATE INDEX IF NOT EXISTS idx_group_purchases_product ON group_purchases(product_id);
CREATE INDEX IF NOT EXISTS idx_group_purchases_creator ON group_purchases(creator_id);
CREATE INDEX IF NOT EXISTS idx_group_purchases_expires ON group_purchases(expires_at);
CREATE INDEX IF NOT EXISTS idx_group_participants_group ON group_purchase_participants(group_purchase_id);
CREATE INDEX IF NOT EXISTS idx_group_participants_user ON group_purchase_participants(user_id);

-- 10. Mettre à jour les enregistrements existants sans code
UPDATE group_purchases 
SET share_code = generate_share_code() 
WHERE share_code IS NULL;

-- 11. Maintenant on peut ajouter la contrainte NOT NULL si elle n'existe pas
-- (Commenté car peut échouer si des données existent sans code)
-- ALTER TABLE group_purchases ALTER COLUMN share_code SET NOT NULL;
