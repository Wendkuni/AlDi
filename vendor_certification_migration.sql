-- ============================================
-- YIIKA Marketplace - Migration Certification Vendeurs
-- ============================================
-- Ajout des champs pour la certification des boutiques
-- Un vendeur est "certifié" s'il a fourni:
-- - Numéro de registre de commerce
-- - CNIB (recto et verso)
-- ============================================

-- 1. Ajouter les colonnes de certification à la table shops
ALTER TABLE shops ADD COLUMN IF NOT EXISTS business_registration_number VARCHAR(100);
ALTER TABLE shops ADD COLUMN IF NOT EXISTS cnib_front_url TEXT;
ALTER TABLE shops ADD COLUMN IF NOT EXISTS cnib_back_url TEXT;
ALTER TABLE shops ADD COLUMN IF NOT EXISTS is_certified BOOLEAN DEFAULT FALSE;
ALTER TABLE shops ADD COLUMN IF NOT EXISTS certified_at TIMESTAMPTZ;

-- 2. Commentaires explicatifs
COMMENT ON COLUMN shops.business_registration_number IS 'Numéro de registre de commerce (RCCM) - optionnel';
COMMENT ON COLUMN shops.cnib_front_url IS 'URL de l''image CNIB recto - optionnel';
COMMENT ON COLUMN shops.cnib_back_url IS 'URL de l''image CNIB verso - optionnel';
COMMENT ON COLUMN shops.is_certified IS 'True si le vendeur a fourni tous les documents (RCCM + CNIB)';
COMMENT ON COLUMN shops.certified_at IS 'Date de certification';

-- 3. Index pour filtrer les boutiques certifiées
CREATE INDEX IF NOT EXISTS idx_shops_is_certified ON shops(is_certified);

-- 4. Fonction pour mettre à jour automatiquement is_certified
CREATE OR REPLACE FUNCTION update_shop_certification()
RETURNS TRIGGER AS $$
BEGIN
  -- Vérifier si tous les documents sont fournis
  IF NEW.business_registration_number IS NOT NULL 
     AND NEW.business_registration_number != ''
     AND NEW.cnib_front_url IS NOT NULL 
     AND NEW.cnib_front_url != ''
     AND NEW.cnib_back_url IS NOT NULL 
     AND NEW.cnib_back_url != ''
  THEN
    NEW.is_certified := TRUE;
    IF OLD.is_certified IS NOT TRUE OR OLD.is_certified IS NULL THEN
      NEW.certified_at := NOW();
    END IF;
  ELSE
    NEW.is_certified := FALSE;
    NEW.certified_at := NULL;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 5. Trigger pour appeler la fonction
DROP TRIGGER IF EXISTS trigger_update_shop_certification ON shops;
CREATE TRIGGER trigger_update_shop_certification
  BEFORE INSERT OR UPDATE ON shops
  FOR EACH ROW
  EXECUTE FUNCTION update_shop_certification();

-- 6. RLS policies pour les documents de certification
-- Les images CNIB sont stockées dans le bucket 'vendor-documents'
-- Seul le propriétaire peut voir ses propres documents
-- Le badge certifié est visible publiquement via is_certified

-- ============================================
-- RÉSULTAT:
-- - Les boutiques avec tous les documents → badge "Certifié" ✓
-- - Les boutiques sans tous les documents → pas de badge
-- ============================================
