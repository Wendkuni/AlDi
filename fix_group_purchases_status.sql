-- =====================================================
-- FIX: Contrainte status de group_purchases
-- Ajouter 'accepted' et 'rejected' aux statuts valides
-- Exécuter ce script dans Supabase SQL Editor
-- =====================================================

-- 1. Supprimer l'ancienne contrainte
ALTER TABLE group_purchases 
DROP CONSTRAINT IF EXISTS group_purchases_status_check;

-- 2. Ajouter la nouvelle contrainte avec tous les statuts nécessaires
-- Statuts du cycle de vie d'un achat groupé:
--   - 'open': Groupe ouvert, en attente de participants
--   - 'pending': Objectif atteint, en attente d'acceptation vendeur
--   - 'accepted': Accepté par le vendeur
--   - 'rejected': Refusé par le vendeur
--   - 'success': Achat finalisé avec succès
--   - 'failed': Échec (expiration, annulation participants)
--   - 'cancelled': Annulé
ALTER TABLE group_purchases 
ADD CONSTRAINT group_purchases_status_check 
CHECK (status IN ('open', 'pending', 'accepted', 'rejected', 'success', 'failed', 'cancelled'));

-- 3. Ajouter une policy pour permettre aux vendeurs de mettre à jour leurs groupes
DROP POLICY IF EXISTS "Vendors can update their group purchases" ON group_purchases;
CREATE POLICY "Vendors can update their group purchases" ON group_purchases
    FOR UPDATE USING (auth.uid() = vendor_id);

-- 4. Vérification
SELECT 
    conname AS constraint_name,
    pg_get_constraintdef(oid) AS definition
FROM pg_constraint 
WHERE conrelid = 'group_purchases'::regclass 
AND contype = 'c';

-- Message de confirmation
DO $$
BEGIN
    RAISE NOTICE '✅ Contrainte status mise à jour avec succès!';
    RAISE NOTICE '   Statuts valides: open, pending, accepted, rejected, success, failed, cancelled';
END $$;
