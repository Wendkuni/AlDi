-- =====================================================
-- Script pour ajouter le champ code-barres aux produits
-- YiiKA Marketplace - Burkina Faso
-- =====================================================

-- Ajouter les colonnes barcode et sku à la table products
-- Le barcode est le code-barres du produit (EAN-13, UPC-A, etc.)
-- Le SKU est le code de stock interne du vendeur

ALTER TABLE products 
ADD COLUMN IF NOT EXISTS barcode TEXT,
ADD COLUMN IF NOT EXISTS sku TEXT;

-- Créer un index sur barcode pour accélérer les recherches
CREATE INDEX IF NOT EXISTS idx_products_barcode ON products(barcode) WHERE barcode IS NOT NULL;

-- Créer un index sur sku pour accélérer les recherches  
CREATE INDEX IF NOT EXISTS idx_products_sku ON products(sku) WHERE sku IS NOT NULL;

-- Ajouter une contrainte d'unicité sur barcode (un code-barres = un produit unique)
-- Note: Plusieurs vendeurs peuvent vendre le même produit avec le même barcode
-- donc on ne fait PAS de contrainte UNIQUE sur barcode seul
-- On pourrait faire UNIQUE sur (vendor_id, barcode) si souhaité

-- Commentaires sur les colonnes
COMMENT ON COLUMN products.barcode IS 'Code-barres du produit (EAN-13, UPC-A, Code 128, etc.)';
COMMENT ON COLUMN products.sku IS 'Code de stock interne du vendeur (Stock Keeping Unit)';

-- =====================================================
-- Instructions pour exécuter ce script:
-- 1. Aller sur Supabase Dashboard > SQL Editor
-- 2. Coller ce script
-- 3. Exécuter
-- =====================================================
