-- =====================================================
-- FIX: Permettre aux livreurs d'accepter les livraisons
-- =====================================================
-- Ce script corrige le problème "Impossible d'accepter"
-- =====================================================

-- ÉTAPE 1: Créer les fonctions helper si elles n'existent pas
-- ==========================================================

-- Fonction pour obtenir l'ID du delivery_person de l'utilisateur actuel
CREATE OR REPLACE FUNCTION get_delivery_person_id()
RETURNS UUID AS $$
BEGIN
    RETURN (
        SELECT id FROM delivery_persons 
        WHERE user_id = auth.uid() 
        AND status = 'active'
        LIMIT 1
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- Fonction pour vérifier si l'utilisateur est un livreur actif
CREATE OR REPLACE FUNCTION is_active_delivery_person()
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM delivery_persons 
        WHERE user_id = auth.uid() 
        AND status = 'active'
        AND is_available = true
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;

-- Fonction plus permissive: vérifie juste si c'est un livreur actif (même non disponible)
CREATE OR REPLACE FUNCTION is_delivery_person()
RETURNS BOOLEAN AS $$
BEGIN
    RETURN EXISTS (
        SELECT 1 FROM delivery_persons 
        WHERE user_id = auth.uid() 
        AND status = 'active'
    );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER STABLE;


-- ÉTAPE 2: Supprimer les anciennes policies problématiques
-- ========================================================

DROP POLICY IF EXISTS "da_select_pending" ON delivery_assignments;
DROP POLICY IF EXISTS "da_select_own" ON delivery_assignments;
DROP POLICY IF EXISTS "da_select_customer" ON delivery_assignments;
DROP POLICY IF EXISTS "da_select_vendor" ON delivery_assignments;
DROP POLICY IF EXISTS "da_insert" ON delivery_assignments;
DROP POLICY IF EXISTS "da_update_pending" ON delivery_assignments;
DROP POLICY IF EXISTS "da_update_own" ON delivery_assignments;
DROP POLICY IF EXISTS "da_all" ON delivery_assignments;
DROP POLICY IF EXISTS "delivery_assignments_all" ON delivery_assignments;


-- ÉTAPE 3: Créer des policies plus permissives pour les livreurs
-- ==============================================================

-- SELECT: Livreurs actifs peuvent voir les pending non assignées
CREATE POLICY "da_select_pending" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND is_delivery_person()  -- Plus permissif: juste être livreur actif
    );

-- SELECT: Livreurs voient leurs propres assignments
CREATE POLICY "da_select_own" ON delivery_assignments
    FOR SELECT USING (
        delivery_person_id IS NOT NULL 
        AND delivery_person_id = get_delivery_person_id()
    );

-- SELECT: Clients voient leurs assignments
CREATE POLICY "da_select_customer" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = delivery_assignments.order_id 
            AND o.customer_id = auth.uid()
        )
    );

-- SELECT: Vendeurs voient leurs assignments
CREATE POLICY "da_select_vendor" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = delivery_assignments.order_id 
            AND o.vendor_id = auth.uid()
        )
    );

-- INSERT: Système peut créer (pour les triggers)
CREATE POLICY "da_insert" ON delivery_assignments
    FOR INSERT WITH CHECK (true);

-- UPDATE: Livreurs peuvent accepter les pending (PAS BESOIN d'être "available")
CREATE POLICY "da_update_accept" ON delivery_assignments
    FOR UPDATE USING (
        -- Soit c'est une pending qu'on veut accepter
        (status = 'pending' AND delivery_person_id IS NULL AND is_delivery_person())
        -- Soit c'est déjà la nôtre
        OR (delivery_person_id = get_delivery_person_id())
    )
    WITH CHECK (
        -- Le nouveau delivery_person_id doit être le nôtre ou null
        (delivery_person_id IS NULL OR delivery_person_id = get_delivery_person_id())
    );


-- ÉTAPE 4: S'assurer que RLS est activé
-- =====================================

ALTER TABLE delivery_assignments ENABLE ROW LEVEL SECURITY;


-- ÉTAPE 5: Vérification
-- =====================

SELECT 'Policies delivery_assignments créées avec succès' AS status;

-- Lister les policies
SELECT policyname, cmd, qual 
FROM pg_policies 
WHERE tablename = 'delivery_assignments';
