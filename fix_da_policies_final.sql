-- ============================================
-- FIX: Policies pour que les assignments restent visibles après acceptation
-- ============================================

-- Supprimer les anciennes policies de delivery_assignments
DO $$
DECLARE
    pol RECORD;
BEGIN
    FOR pol IN SELECT policyname FROM pg_policies WHERE tablename = 'delivery_assignments' LOOP
        EXECUTE format('DROP POLICY IF EXISTS %I ON delivery_assignments', pol.policyname);
    END LOOP;
END $$;

-- Recréer la fonction helper avec cache désactivé
CREATE OR REPLACE FUNCTION get_delivery_person_id()
RETURNS UUID AS $$
DECLARE
    dp_id UUID;
BEGIN
    SELECT id INTO dp_id FROM delivery_persons WHERE user_id = auth.uid() LIMIT 1;
    RETURN dp_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- NOUVELLE POLICY: Livreurs actifs voient TOUTES leurs assignments (pending, assigned, picked_up, delivered)
CREATE POLICY "da_select_all_own" ON delivery_assignments
    FOR SELECT USING (
        delivery_person_id IS NOT NULL 
        AND delivery_person_id = get_delivery_person_id()
    );

-- Livreurs actifs voient les pending non assignées
CREATE POLICY "da_select_pending" ON delivery_assignments
    FOR SELECT USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND is_active_delivery_person()
    );

-- Clients voient leurs assignments
CREATE POLICY "da_select_customer" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_id 
            AND o.customer_id = auth.uid()
        )
    );

-- Vendeurs voient leurs assignments
CREATE POLICY "da_select_vendor" ON delivery_assignments
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders o 
            WHERE o.id = order_id 
            AND o.vendor_id = auth.uid()
        )
    );

-- Insert
CREATE POLICY "da_insert" ON delivery_assignments
    FOR INSERT WITH CHECK (true);

-- Update - livreurs peuvent accepter pending
CREATE POLICY "da_update_pending" ON delivery_assignments
    FOR UPDATE USING (
        status = 'pending' 
        AND delivery_person_id IS NULL
        AND is_active_delivery_person()
    );

-- Update - livreurs peuvent modifier leurs propres assignments
CREATE POLICY "da_update_own" ON delivery_assignments
    FOR UPDATE USING (
        delivery_person_id IS NOT NULL 
        AND delivery_person_id = get_delivery_person_id()
    );

-- Vérification
SELECT policyname, cmd FROM pg_policies WHERE tablename = 'delivery_assignments';

SELECT '✅ Policies delivery_assignments corrigées!' as result;
