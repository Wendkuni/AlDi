-- =====================================================
-- Système de paiement pour achats groupés
-- =====================================================
-- Ce script implémente le flux complet de paiement pour les achats groupés
-- avec validation par montant total et paiement mobile obligatoire
-- =====================================================

-- 1. Ajouter les colonnes nécessaires à group_purchases
ALTER TABLE group_purchases ADD COLUMN IF NOT EXISTS total_amount DECIMAL(12,2) DEFAULT 0;
ALTER TABLE group_purchases ADD COLUMN IF NOT EXISTS paid_amount DECIMAL(12,2) DEFAULT 0;
ALTER TABLE group_purchases ADD COLUMN IF NOT EXISTS payment_deadline TIMESTAMP WITH TIME ZONE;

COMMENT ON COLUMN group_purchases.total_amount IS 'Montant total à collecter (prix × nombre de participants)';
COMMENT ON COLUMN group_purchases.paid_amount IS 'Montant déjà payé par tous les participants';
COMMENT ON COLUMN group_purchases.payment_deadline IS 'Date limite pour finaliser tous les paiements';

-- 2. Ajouter les colonnes nécessaires à group_purchase_participants
ALTER TABLE group_purchase_participants ADD COLUMN IF NOT EXISTS amount_to_pay DECIMAL(12,2) DEFAULT 0;
ALTER TABLE group_purchase_participants ADD COLUMN IF NOT EXISTS amount_paid DECIMAL(12,2) DEFAULT 0;
ALTER TABLE group_purchase_participants ADD COLUMN IF NOT EXISTS paid_by_user_id UUID REFERENCES auth.users(id);
ALTER TABLE group_purchase_participants ADD COLUMN IF NOT EXISTS payment_reference VARCHAR(100);
ALTER TABLE group_purchase_participants ADD COLUMN IF NOT EXISTS paid_at TIMESTAMP WITH TIME ZONE;

COMMENT ON COLUMN group_purchase_participants.amount_to_pay IS 'Montant que ce participant doit payer';
COMMENT ON COLUMN group_purchase_participants.amount_paid IS 'Montant effectivement payé pour ce participant';
COMMENT ON COLUMN group_purchase_participants.paid_by_user_id IS 'ID de l''utilisateur qui a payé (peut être différent si quelqu''un paie pour un autre)';
COMMENT ON COLUMN group_purchase_participants.payment_reference IS 'Référence du paiement mobile';
COMMENT ON COLUMN group_purchase_participants.paid_at IS 'Date/heure du paiement';

-- 3. Ajouter la colonne group_purchase_id à orders si pas déjà présent
ALTER TABLE orders ADD COLUMN IF NOT EXISTS group_purchase_id UUID REFERENCES group_purchases(id);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS is_group_purchase BOOLEAN DEFAULT FALSE;

CREATE INDEX IF NOT EXISTS idx_orders_group_purchase_id ON orders(group_purchase_id);

COMMENT ON COLUMN orders.group_purchase_id IS 'Référence vers l''achat groupé';
COMMENT ON COLUMN orders.is_group_purchase IS 'Badge indiquant que c''est une commande d''achat groupé';

-- 4. Mettre à jour la contrainte de statut des group_purchases
DO $$
BEGIN
    ALTER TABLE group_purchases DROP CONSTRAINT IF EXISTS group_purchases_status_check;
    ALTER TABLE group_purchases ADD CONSTRAINT group_purchases_status_check 
    CHECK (status IN (
        'open',           -- En attente de participants
        'pending',        -- Minimum atteint, attente acceptation vendeur
        'accepted',       -- Accepté par vendeur, en attente de paiements
        'payment_pending',-- Commandes créées, en attente des paiements
        'paid',           -- Tous les paiements reçus
        'processing',     -- Vendeur prépare les commandes
        'completed',      -- Livré/terminé
        'failed',         -- Échoué (délai dépassé, etc.)
        'cancelled',      -- Annulé
        'refunded'        -- Remboursé
    ));
EXCEPTION WHEN others THEN NULL;
END $$;

-- 5. Mettre à jour la contrainte de statut des commandes
DO $$
BEGIN
    ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_status_check;
    ALTER TABLE orders ADD CONSTRAINT orders_status_check 
    CHECK (status IN (
        'pending',           -- En attente (commande normale)
        'pending_payment',   -- En attente de paiement (achat groupé)
        'paid',              -- Payé
        'confirmed',         -- Confirmé par vendeur
        'preparing',         -- En préparation
        'ready',             -- Prêt
        'shipped',           -- Expédié
        'delivered',         -- Livré
        'cancelled',         -- Annulé
        'refunded'           -- Remboursé
    ));
EXCEPTION WHEN others THEN NULL;
END $$;

-- 6. Fonction pour calculer et mettre à jour les montants du groupe
CREATE OR REPLACE FUNCTION update_group_purchase_amounts()
RETURNS TRIGGER AS $$
DECLARE
    v_total DECIMAL(12,2);
    v_paid DECIMAL(12,2);
    v_price DECIMAL(12,2);
    v_participants INT;
BEGIN
    -- Calculer le prix actuel et le nombre de participants
    SELECT 
        CASE 
            WHEN current_participants >= 10 AND group_price_10 IS NOT NULL THEN group_price_10
            WHEN current_participants >= 5 AND group_price_5 IS NOT NULL THEN group_price_5
            WHEN current_participants >= 3 AND group_price_3 IS NOT NULL THEN group_price_3
            WHEN current_participants >= 2 THEN group_price_2
            ELSE original_price
        END,
        current_participants
    INTO v_price, v_participants
    FROM group_purchases
    WHERE id = COALESCE(NEW.group_purchase_id, OLD.group_purchase_id);
    
    -- Calculer le montant total
    v_total := v_price * v_participants;
    
    -- Calculer le montant payé
    SELECT COALESCE(SUM(amount_paid), 0)
    INTO v_paid
    FROM group_purchase_participants
    WHERE group_purchase_id = COALESCE(NEW.group_purchase_id, OLD.group_purchase_id);
    
    -- Mettre à jour le groupe
    UPDATE group_purchases
    SET 
        total_amount = v_total,
        paid_amount = v_paid,
        updated_at = NOW()
    WHERE id = COALESCE(NEW.group_purchase_id, OLD.group_purchase_id);
    
    -- Vérifier si le montant total est atteint
    IF v_paid >= v_total AND v_total > 0 THEN
        UPDATE group_purchases
        SET status = 'paid'
        WHERE id = COALESCE(NEW.group_purchase_id, OLD.group_purchase_id)
        AND status = 'payment_pending';
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 7. Trigger pour mettre à jour les montants quand un paiement est enregistré
DROP TRIGGER IF EXISTS on_participant_payment_update ON group_purchase_participants;
CREATE TRIGGER on_participant_payment_update
    AFTER UPDATE OF amount_paid ON group_purchase_participants
    FOR EACH ROW
    EXECUTE FUNCTION update_group_purchase_amounts();

-- 8. Fonction pour initialiser les montants à payer de chaque participant
CREATE OR REPLACE FUNCTION initialize_participant_payment_amounts(p_group_id UUID)
RETURNS void AS $$
DECLARE
    v_price DECIMAL(12,2);
    v_participants INT;
BEGIN
    -- Calculer le prix actuel
    SELECT 
        CASE 
            WHEN current_participants >= 10 AND group_price_10 IS NOT NULL THEN group_price_10
            WHEN current_participants >= 5 AND group_price_5 IS NOT NULL THEN group_price_5
            WHEN current_participants >= 3 AND group_price_3 IS NOT NULL THEN group_price_3
            WHEN current_participants >= 2 THEN group_price_2
            ELSE original_price
        END,
        current_participants
    INTO v_price, v_participants
    FROM group_purchases
    WHERE id = p_group_id;
    
    -- Mettre à jour chaque participant
    UPDATE group_purchase_participants
    SET amount_to_pay = v_price
    WHERE group_purchase_id = p_group_id;
    
    -- Mettre à jour le montant total du groupe
    UPDATE group_purchases
    SET 
        total_amount = v_price * v_participants,
        payment_deadline = NOW() + INTERVAL '24 hours'
    WHERE id = p_group_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 9. Fonction pour enregistrer un paiement (peut payer pour soi ou pour d'autres)
CREATE OR REPLACE FUNCTION record_group_payment(
    p_group_id UUID,
    p_payer_user_id UUID,
    p_amount DECIMAL(12,2),
    p_payment_reference VARCHAR(100),
    p_target_user_ids UUID[] DEFAULT NULL -- Si NULL, paie pour soi-même
)
RETURNS jsonb AS $$
DECLARE
    v_remaining DECIMAL(12,2);
    v_target_id UUID;
    v_participant_debt DECIMAL(12,2);
    v_to_pay DECIMAL(12,2);
    v_result jsonb := '{"success": true, "payments": []}'::jsonb;
BEGIN
    v_remaining := p_amount;
    
    -- Si pas de cibles spécifiées, payer pour soi-même d'abord
    IF p_target_user_ids IS NULL THEN
        p_target_user_ids := ARRAY[p_payer_user_id];
    END IF;
    
    -- Payer pour chaque cible
    FOREACH v_target_id IN ARRAY p_target_user_ids
    LOOP
        IF v_remaining <= 0 THEN
            EXIT;
        END IF;
        
        -- Calculer la dette restante de ce participant
        SELECT amount_to_pay - COALESCE(amount_paid, 0)
        INTO v_participant_debt
        FROM group_purchase_participants
        WHERE group_purchase_id = p_group_id AND user_id = v_target_id;
        
        IF v_participant_debt IS NULL OR v_participant_debt <= 0 THEN
            CONTINUE;
        END IF;
        
        -- Calculer combien payer pour ce participant
        v_to_pay := LEAST(v_remaining, v_participant_debt);
        
        -- Enregistrer le paiement
        UPDATE group_purchase_participants
        SET 
            amount_paid = COALESCE(amount_paid, 0) + v_to_pay,
            paid_by_user_id = p_payer_user_id,
            payment_reference = p_payment_reference,
            paid_at = NOW(),
            payment_status = CASE 
                WHEN COALESCE(amount_paid, 0) + v_to_pay >= amount_to_pay THEN 'paid'
                ELSE 'partial'
            END
        WHERE group_purchase_id = p_group_id AND user_id = v_target_id;
        
        v_remaining := v_remaining - v_to_pay;
        
        -- Ajouter au résultat
        v_result := jsonb_set(
            v_result, 
            '{payments}', 
            v_result->'payments' || jsonb_build_object(
                'user_id', v_target_id,
                'amount', v_to_pay
            )
        );
    END LOOP;
    
    -- S'il reste de l'argent, on peut payer pour les autres participants non payés
    IF v_remaining > 0 THEN
        FOR v_target_id, v_participant_debt IN 
            SELECT user_id, amount_to_pay - COALESCE(amount_paid, 0)
            FROM group_purchase_participants
            WHERE group_purchase_id = p_group_id 
            AND (amount_paid IS NULL OR amount_paid < amount_to_pay)
            AND user_id != ALL(p_target_user_ids)
            ORDER BY joined_at
        LOOP
            IF v_remaining <= 0 THEN
                EXIT;
            END IF;
            
            v_to_pay := LEAST(v_remaining, v_participant_debt);
            
            UPDATE group_purchase_participants
            SET 
                amount_paid = COALESCE(amount_paid, 0) + v_to_pay,
                paid_by_user_id = p_payer_user_id,
                payment_reference = p_payment_reference,
                paid_at = NOW(),
                payment_status = CASE 
                    WHEN COALESCE(amount_paid, 0) + v_to_pay >= amount_to_pay THEN 'paid'
                    ELSE 'partial'
                END
            WHERE group_purchase_id = p_group_id AND user_id = v_target_id;
            
            v_remaining := v_remaining - v_to_pay;
            
            v_result := jsonb_set(
                v_result, 
                '{payments}', 
                v_result->'payments' || jsonb_build_object(
                    'user_id', v_target_id,
                    'amount', v_to_pay
                )
            );
        END LOOP;
    END IF;
    
    v_result := jsonb_set(v_result, '{remaining}', to_jsonb(v_remaining));
    
    RETURN v_result;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 10. Fonction pour créer les commandes quand le groupe est entièrement payé
CREATE OR REPLACE FUNCTION create_group_purchase_orders()
RETURNS TRIGGER AS $$
DECLARE
    v_participant RECORD;
    v_product RECORD;
    v_order_id UUID;
    v_order_number VARCHAR(20);
BEGIN
    -- Seulement si le statut passe à 'paid'
    IF NEW.status = 'paid' AND OLD.status = 'payment_pending' THEN
        -- Récupérer les infos du produit
        SELECT p.*, s.id as shop_id
        INTO v_product
        FROM products p
        JOIN shops s ON p.shop_id = s.id
        WHERE p.id = NEW.product_id;
        
        -- Créer une commande pour chaque participant
        FOR v_participant IN 
            SELECT * FROM group_purchase_participants 
            WHERE group_purchase_id = NEW.id
        LOOP
            -- Générer un numéro de commande
            v_order_number := 'GP' || EXTRACT(EPOCH FROM NOW())::BIGINT::TEXT || 
                             SUBSTRING(v_participant.user_id::TEXT, 1, 4);
            
            -- Créer la commande
            INSERT INTO orders (
                order_number,
                customer_id,
                shop_id,
                total_amount,
                status,
                payment_method,
                delivery_mode,
                notes,
                group_purchase_id,
                is_group_purchase
            ) VALUES (
                v_order_number,
                v_participant.user_id,
                v_product.shop_id,
                v_participant.amount_to_pay,
                'paid',
                'mobile_money',
                'pickup',
                'Achat groupé #' || NEW.share_code,
                NEW.id,
                TRUE
            )
            RETURNING id INTO v_order_id;
            
            -- Ajouter l'item
            INSERT INTO order_items (
                order_id,
                product_id,
                quantity,
                unit_price,
                total_price
            ) VALUES (
                v_order_id,
                NEW.product_id,
                1,
                v_participant.amount_to_pay,
                v_participant.amount_to_pay
            );
            
            -- Mettre à jour le participant avec l'ID de commande
            UPDATE group_purchase_participants
            SET order_id = v_order_id
            WHERE id = v_participant.id;
        END LOOP;
        
        -- Passer le groupe en processing
        NEW.status := 'processing';
        
        -- Notifier le vendeur
        INSERT INTO notifications (user_id, title, body, type, data)
        VALUES (
            NEW.vendor_id,
            '🎉 Achat groupé payé !',
            'Tous les participants ont payé. ' || 
            (SELECT COUNT(*) FROM group_purchase_participants WHERE group_purchase_id = NEW.id) || 
            ' commandes à préparer.',
            'group_purchase',
            jsonb_build_object(
                'group_purchase_id', NEW.id,
                'total_amount', NEW.total_amount
            )
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 11. Trigger pour créer les commandes quand payé
DROP TRIGGER IF EXISTS on_group_purchase_paid ON group_purchases;
CREATE TRIGGER on_group_purchase_paid
    BEFORE UPDATE OF status ON group_purchases
    FOR EACH ROW
    WHEN (NEW.status = 'paid')
    EXECUTE FUNCTION create_group_purchase_orders();

-- 12. Vue pour afficher le statut de paiement d'un groupe
CREATE OR REPLACE VIEW group_purchase_payment_status AS
SELECT 
    gp.id,
    gp.share_code,
    gp.status,
    gp.total_amount,
    gp.paid_amount,
    gp.total_amount - gp.paid_amount AS remaining_amount,
    gp.payment_deadline,
    gp.current_participants,
    CASE 
        WHEN gp.current_participants >= 10 AND gp.group_price_10 IS NOT NULL THEN gp.group_price_10
        WHEN gp.current_participants >= 5 AND gp.group_price_5 IS NOT NULL THEN gp.group_price_5
        WHEN gp.current_participants >= 3 AND gp.group_price_3 IS NOT NULL THEN gp.group_price_3
        WHEN gp.current_participants >= 2 THEN gp.group_price_2
        ELSE gp.original_price
    END AS unit_price,
    (
        SELECT jsonb_agg(jsonb_build_object(
            'user_id', gpp.user_id,
            'amount_to_pay', gpp.amount_to_pay,
            'amount_paid', COALESCE(gpp.amount_paid, 0),
            'payment_status', gpp.payment_status,
            'paid_by', gpp.paid_by_user_id,
            'paid_at', gpp.paid_at
        ))
        FROM group_purchase_participants gpp
        WHERE gpp.group_purchase_id = gp.id
    ) AS participants_payment
FROM group_purchases gp;

-- 13. Politique RLS pour la vue
DROP POLICY IF EXISTS "Users can view their group payment status" ON group_purchases;

-- Vérification
SELECT 'Script exécuté avec succès' AS status;
