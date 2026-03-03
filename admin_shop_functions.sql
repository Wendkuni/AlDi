-- ============================================
-- YIIKA - Fonctions Admin pour gestion des boutiques
-- ============================================
-- Ces fonctions utilisent SECURITY DEFINER pour contourner les RLS
-- et permettre aux admins de gérer les boutiques
-- ============================================

-- ============================================
-- 1. Fonction pour activer une boutique
-- ============================================
CREATE OR REPLACE FUNCTION admin_activate_shop(shop_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shop RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin (la colonne est 'id' pas 'user_id')
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour la boutique (sans verified_at qui n'existe pas)
  UPDATE shops 
  SET is_verified = true, 
      updated_at = NOW()
  WHERE id = shop_id_param
  RETURNING * INTO v_shop;
  
  IF v_shop IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Boutique non trouvée');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'shop_id', v_shop.id,
    'name', v_shop.name,
    'is_verified', v_shop.is_verified
  );
END;
$$;

-- ============================================
-- 2. Fonction pour désactiver une boutique
-- ============================================
CREATE OR REPLACE FUNCTION admin_deactivate_shop(shop_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shop RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour la boutique
  UPDATE shops 
  SET is_verified = false, 
      is_certified = false,
      updated_at = NOW()
  WHERE id = shop_id_param
  RETURNING * INTO v_shop;
  
  IF v_shop IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Boutique non trouvée');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'shop_id', v_shop.id,
    'name', v_shop.name,
    'is_verified', v_shop.is_verified
  );
END;
$$;

-- ============================================
-- 3. Fonction pour certifier une boutique
-- ============================================
CREATE OR REPLACE FUNCTION admin_certify_shop(shop_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shop RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- La boutique doit être active pour être certifiée
  IF NOT EXISTS (SELECT 1 FROM shops WHERE id = shop_id_param AND is_verified = true) THEN
    RETURN jsonb_build_object('success', false, 'error', 'La boutique doit être active avant certification');
  END IF;
  
  -- Mettre à jour la boutique (sans certified_at qui n'existe pas)
  UPDATE shops 
  SET is_certified = true, 
      updated_at = NOW()
  WHERE id = shop_id_param
  RETURNING * INTO v_shop;
  
  IF v_shop IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Boutique non trouvée');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'shop_id', v_shop.id,
    'name', v_shop.name,
    'is_certified', v_shop.is_certified
  );
END;
$$;

-- ============================================
-- 4. Fonction pour retirer la certification
-- ============================================
CREATE OR REPLACE FUNCTION admin_revoke_certification(shop_id_param UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_shop RECORD;
  v_is_admin BOOLEAN;
BEGIN
  -- Vérifier si l'utilisateur est admin
  SELECT EXISTS (
    SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true
  ) INTO v_is_admin;
  
  IF NOT v_is_admin THEN
    RETURN jsonb_build_object('success', false, 'error', 'Accès non autorisé');
  END IF;
  
  -- Mettre à jour la boutique (sans certified_at qui n'existe pas)
  UPDATE shops 
  SET is_certified = false, 
      updated_at = NOW()
  WHERE id = shop_id_param
  RETURNING * INTO v_shop;
  
  IF v_shop IS NULL THEN
    RETURN jsonb_build_object('success', false, 'error', 'Boutique non trouvée');
  END IF;
  
  RETURN jsonb_build_object(
    'success', true, 
    'shop_id', v_shop.id,
    'name', v_shop.name,
    'is_certified', v_shop.is_certified
  );
END;
$$;

-- ============================================
-- ALTERNATIVE: Ajouter une politique RLS pour admins
-- ============================================
-- Si vous préférez utiliser les politiques RLS directement :

-- Politique pour permettre aux admins de voir TOUTES les boutiques
DROP POLICY IF EXISTS "Admins can view all shops" ON shops;
CREATE POLICY "Admins can view all shops"
  ON shops FOR SELECT
  USING (
    is_active = true 
    OR EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
  );

-- Politique pour permettre aux admins de modifier les boutiques
DROP POLICY IF EXISTS "Admins can update any shop" ON shops;
CREATE POLICY "Admins can update any shop"
  ON shops FOR UPDATE
  USING (
    auth.uid() = vendor_id 
    OR EXISTS (SELECT 1 FROM admins WHERE id = auth.uid() AND is_active = true)
  );

-- ============================================
-- 5. Politiques RLS pour la table ADMINS
-- ============================================
-- IMPORTANT: Ces politiques permettent aux admins de s'authentifier

-- Activer RLS sur admins si pas déjà fait
ALTER TABLE admins ENABLE ROW LEVEL SECURITY;

-- Permettre aux utilisateurs de voir leur propre entrée admin
DROP POLICY IF EXISTS "Users can view own admin record" ON admins;
CREATE POLICY "Users can view own admin record"
  ON admins FOR SELECT
  USING (id = auth.uid());

-- Permettre aux super_admins de voir tous les admins
DROP POLICY IF EXISTS "Super admins can view all admins" ON admins;
CREATE POLICY "Super admins can view all admins"
  ON admins FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM admins a 
      WHERE a.id = auth.uid() 
      AND a.is_active = true 
      AND a.role = 'super_admin'
    )
  );

-- Permettre aux super_admins de créer des admins
DROP POLICY IF EXISTS "Super admins can insert admins" ON admins;
CREATE POLICY "Super admins can insert admins"
  ON admins FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM admins a 
      WHERE a.id = auth.uid() 
      AND a.is_active = true 
      AND a.role = 'super_admin'
    )
  );

-- Permettre aux super_admins de modifier les admins
DROP POLICY IF EXISTS "Super admins can update admins" ON admins;
CREATE POLICY "Super admins can update admins"
  ON admins FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM admins a 
      WHERE a.id = auth.uid() 
      AND a.is_active = true 
      AND a.role = 'super_admin'
    )
  );

-- ============================================
-- FIN - Exécutez ce script dans Supabase SQL Editor
-- ============================================
