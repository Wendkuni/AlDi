-- ============================================
-- YIIKA - Ajout du QR Code pour récupération livreur
-- ============================================
-- Ce script ajoute les colonnes nécessaires pour le flux:
-- 1. Vendeur génère QR code
-- 2. Livreur scanne pour confirmer récupération
-- 3. Client notifié automatiquement
-- ============================================

-- 1. Ajouter les colonnes pour le QR code vendeur->livreur
ALTER TABLE public.orders 
ADD COLUMN IF NOT EXISTS vendor_pickup_code TEXT,
ADD COLUMN IF NOT EXISTS vendor_pickup_code_generated_at TIMESTAMPTZ,
ADD COLUMN IF NOT EXISTS picked_up_by_deliverer_at TIMESTAMPTZ;

-- 2. Ajouter le statut 'ready_for_pickup' à la contrainte si pas déjà présent
-- (permet au vendeur de marquer la commande comme prête pour le livreur)
ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS order_status_check;
ALTER TABLE public.orders ADD CONSTRAINT order_status_check 
CHECK (status IN (
  'pending',           -- En attente de confirmation
  'confirmed',         -- Confirmée par le vendeur
  'preparing',         -- En préparation
  'ready_for_pickup',  -- Prête pour récupération (livreur ou client)
  'ready_pickup',      -- Alias pour compatibilité
  'assigned',          -- Assignée à un livreur
  'picked_up',         -- Récupérée par le livreur
  'in_transit',        -- En cours de livraison
  'shipped',           -- Expédiée (alias)
  'delivered',         -- Livrée
  'completed',         -- Terminée (paiement reçu)
  'cancelled',         -- Annulée
  'refunded'           -- Remboursée
));

-- 3. Commentaires pour documentation
COMMENT ON COLUMN orders.vendor_pickup_code IS 'Code QR généré par le vendeur pour que le livreur confirme la récupération';
COMMENT ON COLUMN orders.vendor_pickup_code_generated_at IS 'Horodatage de génération du code QR vendeur';
COMMENT ON COLUMN orders.picked_up_by_deliverer_at IS 'Horodatage de récupération du colis par le livreur (scan QR confirmé)';

-- 4. Index pour recherche rapide par code
CREATE INDEX IF NOT EXISTS idx_orders_vendor_pickup_code 
ON public.orders(vendor_pickup_code) 
WHERE vendor_pickup_code IS NOT NULL;

-- 5. Vérifier les colonnes ajoutées
SELECT column_name, data_type, is_nullable
FROM information_schema.columns 
WHERE table_name = 'orders' 
  AND column_name IN ('vendor_pickup_code', 'vendor_pickup_code_generated_at', 'picked_up_by_deliverer_at')
ORDER BY column_name;

-- ============================================
-- FLUX COMPLET DE LIVRAISON ALDI
-- ============================================
-- 1. Client passe commande avec mode 'aldi_delivery'
-- 2. Vendeur prépare la commande (status: 'preparing')
-- 3. Vendeur clique "Commande prête" (status: 'ready_for_pickup')
-- 4. Un livreur AlDi accepte la livraison (delivery_assignment créé, status: 'assigned')
-- 5. Livreur arrive chez le vendeur et clique "Scanner QR"
-- 6. Vendeur affiche son QR code
-- 7. Livreur scanne le QR → confirmation récupération
--    - delivery_assignment.status = 'picked_up'
--    - orders.status = 'in_transit'
--    - CLIENT notifié: "Votre livreur a récupéré votre colis!"
--    - VENDEUR notifié: "Colis remis au livreur"
-- 8. Livreur arrive chez le client et affiche son QR code
-- 9. Client scanne le QR du livreur → confirmation réception
--    - orders.status = 'delivered' puis 'completed'
--    - VENDEUR notifié: "Paiement libéré!"
-- ============================================
