-- ============================================
-- YIIKA - Fix Certification MANUELLE uniquement
-- ============================================
-- Ce script supprime le trigger automatique
-- La certification ne se fait QUE par l'admin
-- ============================================

-- 1. SUPPRIMER le trigger automatique
DROP TRIGGER IF EXISTS trigger_update_shop_certification ON shops;
DROP FUNCTION IF EXISTS update_shop_certification();

-- 2. S'assurer que is_certified peut être mis à FALSE
-- Mettre à FALSE toutes les boutiques certifiées automatiquement
-- (Optionnel - décommenter si vous voulez repartir de zéro)
-- UPDATE shops SET is_certified = FALSE, certified_at = NULL;

-- 3. Recréer la fonction admin_revoke_certification (corrigée)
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
  
  -- Mettre à jour la boutique - FORCER is_certified = false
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

-- 4. Recréer la fonction admin_certify_shop (pour certification manuelle)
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
  
  -- Mettre à jour la boutique - CERTIFICATION MANUELLE par admin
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
-- VÉRIFICATION: Après exécution, vérifier que le trigger n'existe plus
-- ============================================
-- SELECT * FROM pg_trigger WHERE tgname = 'trigger_update_shop_certification';
-- Doit retourner 0 lignes

-- ============================================
-- FIN - Exécutez ce script dans Supabase SQL Editor
-- ============================================
