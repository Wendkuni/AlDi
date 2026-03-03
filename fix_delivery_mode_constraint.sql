-- ============================================
-- FIX: Contrainte delivery_mode pour la table orders
-- Problème: La contrainte actuelle n'accepte que 'delivery', 'pickup'
-- Solution: Ajouter 'vendor_delivery' et 'aldi_delivery'
-- ============================================

-- 1. Supprimer l'ancienne contrainte
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_delivery_mode_check;

-- 2. Créer la nouvelle contrainte avec tous les modes
ALTER TABLE orders ADD CONSTRAINT orders_delivery_mode_check 
    CHECK (delivery_mode IN (
        'pickup',           -- Retrait en boutique
        'delivery',         -- Livraison (ancien mode générique)
        'vendor_delivery',  -- Livraison par le vendeur
        'aldi_delivery',    -- Livraison par AlDi (avec suivi GPS)
        'yiika_delivery'    -- Ancien nom (compatibilité)
    ));

-- 3. Mettre à jour les anciennes commandes avec 'delivery' vers 'vendor_delivery'
UPDATE orders 
SET delivery_mode = 'vendor_delivery' 
WHERE delivery_mode = 'delivery';

-- 4. Vérification
SELECT DISTINCT delivery_mode, COUNT(*) as count 
FROM orders 
GROUP BY delivery_mode;

-- ============================================
-- IMPORTANT: Exécuter ce script dans Supabase SQL Editor
-- ============================================
