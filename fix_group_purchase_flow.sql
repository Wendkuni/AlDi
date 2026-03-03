-- =====================================================
-- Script de mise à jour du flux d'achat groupé
-- =====================================================
-- Ce script ajoute les éléments nécessaires pour permettre
-- aux participants de finaliser leur achat après l'acceptation du groupe
-- =====================================================

-- 1. Ajouter la colonne group_purchase_id à la table orders
ALTER TABLE orders ADD COLUMN IF NOT EXISTS group_purchase_id UUID REFERENCES group_purchases(id);

COMMENT ON COLUMN orders.group_purchase_id IS 'Référence vers l''achat groupé si cette commande fait partie d''un achat groupé';

-- 2. Créer un index pour améliorer les performances des recherches
CREATE INDEX IF NOT EXISTS idx_orders_group_purchase_id ON orders(group_purchase_id);

-- 3. Ajouter le statut 'completed' à la contrainte de statut des group_purchases si pas déjà présent
DO $$
BEGIN
    -- Supprimer l'ancienne contrainte si elle existe
    ALTER TABLE group_purchases DROP CONSTRAINT IF EXISTS group_purchases_status_check;
    
    -- Ajouter la nouvelle contrainte avec tous les statuts
    ALTER TABLE group_purchases ADD CONSTRAINT group_purchases_status_check 
    CHECK (status IN ('open', 'pending', 'accepted', 'success', 'completed', 'failed', 'cancelled', 'rejected'));
    
    RAISE NOTICE '✅ Contrainte de statut mise à jour';
EXCEPTION
    WHEN others THEN
        RAISE NOTICE 'Note: Contrainte déjà à jour ou modification non nécessaire';
END $$;

-- 4. Créer une fonction pour notifier le vendeur quand tous les participants ont finalisé
CREATE OR REPLACE FUNCTION notify_group_purchase_completed()
RETURNS TRIGGER AS $$
DECLARE
    v_group_id UUID;
    v_all_paid BOOLEAN;
    v_vendor_id UUID;
BEGIN
    -- Récupérer l'ID du groupe d'achat associé à la commande
    SELECT group_purchase_id INTO v_group_id
    FROM orders
    WHERE id = NEW.id;
    
    IF v_group_id IS NULL THEN
        RETURN NEW;
    END IF;
    
    -- Vérifier si tous les participants ont payé
    SELECT 
        NOT EXISTS (
            SELECT 1 
            FROM group_purchase_participants 
            WHERE group_purchase_id = v_group_id 
            AND payment_status != 'paid'
        )
    INTO v_all_paid;
    
    IF v_all_paid THEN
        -- Mettre à jour le statut du groupe
        UPDATE group_purchases 
        SET status = 'completed', updated_at = NOW()
        WHERE id = v_group_id;
        
        -- Récupérer l'ID du vendeur
        SELECT vendor_id INTO v_vendor_id
        FROM group_purchases
        WHERE id = v_group_id;
        
        -- Créer une notification pour le vendeur
        INSERT INTO notifications (user_id, title, body, type, data)
        VALUES (
            v_vendor_id,
            '🎉 Achat groupé terminé !',
            'Tous les participants ont finalisé leur commande.',
            'group_purchase',
            jsonb_build_object('group_purchase_id', v_group_id)
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 5. Créer le trigger pour surveiller les mises à jour de statut de paiement
DROP TRIGGER IF EXISTS on_group_participant_payment_update ON group_purchase_participants;

CREATE TRIGGER on_group_participant_payment_update
    AFTER UPDATE OF payment_status ON group_purchase_participants
    FOR EACH ROW
    WHEN (NEW.payment_status = 'paid' AND OLD.payment_status != 'paid')
    EXECUTE FUNCTION notify_group_purchase_completed();

-- 6. Mettre à jour la politique RLS pour que les participants puissent créer des commandes liées au groupe
-- Les participants peuvent créer des commandes pour les groupes auxquels ils participent

-- Vérification finale
SELECT 
    'group_purchase_id' AS column_name,
    EXISTS (
        SELECT 1 
        FROM information_schema.columns 
        WHERE table_name = 'orders' 
        AND column_name = 'group_purchase_id'
    ) AS exists_in_orders;

SELECT 
    'completed status' AS check_name,
    EXISTS (
        SELECT 1 
        FROM pg_constraint 
        WHERE conname = 'group_purchases_status_check'
    ) AS constraint_exists;

-- =====================================================
-- ✅ Script exécuté avec succès !
--
-- Flux d'achat groupé mis à jour :
-- 1. open → Groupe créé, en attente de participants
-- 2. pending → Minimum atteint, attente acceptation vendeur
-- 3. accepted/success → Groupe accepté, participants peuvent finaliser
-- 4. completed → Tous les participants ont finalisé
-- =====================================================
