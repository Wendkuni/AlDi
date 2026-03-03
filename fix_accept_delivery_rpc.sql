-- =====================================================
-- FIX RADICAL: RPC pour accepter une livraison
-- =====================================================
-- Cette fonction bypasse les RLS problématiques
-- SANS limite de livraisons simultanées
-- =====================================================

-- Supprimer l'ancienne fonction si elle existe
DROP FUNCTION IF EXISTS accept_delivery(UUID, UUID);
DROP FUNCTION IF EXISTS accept_delivery(UUID);

-- Créer la fonction RPC pour accepter une livraison
CREATE OR REPLACE FUNCTION accept_delivery(
    p_assignment_id UUID
)
RETURNS JSON AS $$
DECLARE
    v_delivery_person_id UUID;
    v_result JSON;
BEGIN
    -- 1. Vérifier que l'utilisateur est un livreur actif
    SELECT id INTO v_delivery_person_id
    FROM delivery_persons
    WHERE user_id = auth.uid()
    AND status = 'active'
    LIMIT 1;
    
    IF v_delivery_person_id IS NULL THEN
        RETURN json_build_object(
            'success', false,
            'error', 'Vous n''êtes pas enregistré comme livreur actif'
        );
    END IF;
    
    -- 2. Vérifier que la livraison est disponible (pending et non assignée)
    IF NOT EXISTS (
        SELECT 1 FROM delivery_assignments
        WHERE id = p_assignment_id
        AND status = 'pending'
        AND delivery_person_id IS NULL
    ) THEN
        RETURN json_build_object(
            'success', false,
            'error', 'Cette livraison n''est plus disponible'
        );
    END IF;
    
    -- 3. Assigner la livraison au livreur (PAS DE LIMITE!)
    UPDATE delivery_assignments
    SET 
        delivery_person_id = v_delivery_person_id,
        status = 'assigned',
        assigned_at = NOW()
    WHERE id = p_assignment_id
    AND status = 'pending'
    AND delivery_person_id IS NULL;
    
    -- 4. Vérifier que l'update a fonctionné
    IF NOT FOUND THEN
        RETURN json_build_object(
            'success', false,
            'error', 'Erreur lors de l''assignation - livraison peut-être déjà prise'
        );
    END IF;
    
    -- 5. Retourner le succès avec les infos
    RETURN json_build_object(
        'success', true,
        'delivery_person_id', v_delivery_person_id,
        'assignment_id', p_assignment_id,
        'message', 'Livraison acceptée avec succès'
    );
    
EXCEPTION WHEN OTHERS THEN
    RETURN json_build_object(
        'success', false,
        'error', SQLERRM
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- Donner les permissions d'exécution
GRANT EXECUTE ON FUNCTION accept_delivery(UUID) TO authenticated;

-- Vérification
SELECT 'Fonction accept_delivery créée avec succès!' AS status;
