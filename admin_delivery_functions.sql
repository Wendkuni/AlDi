-- ============================================
-- YIIKA - Fonctions Admin pour gestion des LIVREURS
-- ============================================
-- Ces fonctions utilisent SECURITY DEFINER pour contourner les RLS
-- ============================================

-- 1. Fonction pour activer un livreur
CREATE OR REPLACE FUNCTION admin_activate_deliverer(user_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_delivery RECORD;
  v_is_admin BOOLEAN;
  v_user RECORD;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Récupérer les infos de l'utilisateur
  SELECT * INTO v_user FROM users WHERE id = user_id_param;
  
  IF v_user IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Utilisateur non trouvé');
  END IF;
  
  -- Vérifier si le profil delivery existe
  SELECT * INTO v_delivery FROM delivery_persons WHERE user_id = user_id_param;
  
  IF v_delivery IS NOT NULL THEN
    -- Mettre à jour le profil existant
    UPDATE delivery_persons 
    SET status = 'active',
        is_available = true,
        updated_at = NOW()
    WHERE user_id = user_id_param
    RETURNING * INTO v_delivery;
  ELSE
    -- Créer un nouveau profil delivery
    INSERT INTO delivery_persons (
      user_id,
      full_name,
      phone,
      status,
      is_available
    ) VALUES (
      user_id_param,
      COALESCE(v_user.full_name, 'Livreur'),
      COALESCE(v_user.phone, ''),
      'active',
      true
    )
    RETURNING * INTO v_delivery;
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'delivery_person_id', v_delivery.id,
    'user_id', v_delivery.user_id,
    'status', v_delivery.status,
    'is_available', v_delivery.is_available
  );
END;
$$;

-- 2. Fonction pour désactiver un livreur
CREATE OR REPLACE FUNCTION admin_deactivate_deliverer(user_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_delivery RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour le profil delivery
  UPDATE delivery_persons 
  SET status = 'suspended',
      is_available = false,
      updated_at = NOW()
  WHERE user_id = user_id_param
  RETURNING * INTO v_delivery;
  
  IF v_delivery IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Profil livreur non trouvé');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'delivery_person_id', v_delivery.id,
    'user_id', v_delivery.user_id,
    'status', v_delivery.status
  );
END;
$$;

-- 3. Fonction pour vérifier l'identité d'un livreur
CREATE OR REPLACE FUNCTION admin_verify_deliverer_id(user_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_delivery RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour le profil delivery
  UPDATE delivery_persons 
  SET id_card_verified = true,
      updated_at = NOW()
  WHERE user_id = user_id_param
  RETURNING * INTO v_delivery;
  
  IF v_delivery IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Profil livreur non trouvé');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'delivery_person_id', v_delivery.id,
    'id_card_verified', v_delivery.id_card_verified
  );
END;
$$;

-- 4. Fonction pour rejeter un livreur
CREATE OR REPLACE FUNCTION admin_reject_deliverer(user_id_param UUID, rejection_reason_param TEXT DEFAULT NULL)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_delivery RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour le profil delivery
  UPDATE delivery_persons 
  SET status = 'rejected',
      is_available = false,
      updated_at = NOW()
  WHERE user_id = user_id_param
  RETURNING * INTO v_delivery;
  
  IF v_delivery IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Profil livreur non trouvé');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'delivery_person_id', v_delivery.id,
    'status', v_delivery.status
  );
END;
$$;

-- 5. Politique RLS pour permettre aux admins de voir tous les livreurs
DROP POLICY IF EXISTS "Admins can view all delivery_persons" ON delivery_persons;
CREATE POLICY "Admins can view all delivery_persons"
  ON delivery_persons FOR SELECT
  USING (
    user_id = auth.uid() 
    OR EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
  );

DROP POLICY IF EXISTS "Admins can update delivery_persons" ON delivery_persons;
CREATE POLICY "Admins can update delivery_persons"
  ON delivery_persons FOR UPDATE
  USING (
    user_id = auth.uid() 
    OR EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
  );

DROP POLICY IF EXISTS "Admins can insert delivery_persons" ON delivery_persons;
CREATE POLICY "Admins can insert delivery_persons"
  ON delivery_persons FOR INSERT
  WITH CHECK (
    user_id = auth.uid() 
    OR EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
  );

-- ============================================
-- FIN - Exécutez ce script dans Supabase SQL Editor
-- ============================================
