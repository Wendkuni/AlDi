-- Migration pour ajouter le statut 'arrived' aux commandes pickup
-- Permet au client de signaler son arrivée à la boutique

-- 1. Supprimer l'ancienne contrainte
ALTER TABLE orders DROP CONSTRAINT IF EXISTS order_status_check;

-- 2. Ajouter la nouvelle contrainte avec le statut 'arrived'
ALTER TABLE orders ADD CONSTRAINT order_status_check CHECK (
  status IN (
    'pending',      -- En attente (nouvelle commande)
    'confirmed',    -- Confirmé par le vendeur
    'preparing',    -- En préparation
    'ready_pickup', -- Prêt pour retrait (pickup)
    'arrived',      -- Client arrivé à la boutique (NOUVEAU)
    'shipped',      -- En cours de livraison
    'delivered',    -- Livré / Retiré par le client (en attente de confirmation)
    'completed',    -- Terminé (confirmé par le client)
    'cancelled',    -- Annulé
    'expired',      -- Expiré (délai dépassé)
    'refunded'      -- Remboursé
  )
);

-- 3. Ajouter la colonne pour enregistrer l'heure d'arrivée du client
ALTER TABLE orders ADD COLUMN IF NOT EXISTS arrived_at TIMESTAMP WITH TIME ZONE;

-- 4. Commentaire pour documentation
COMMENT ON COLUMN orders.arrived_at IS 'Horodatage de l''arrivée du client à la boutique pour les commandes pickup';

-- Note: Le circuit pour les commandes pickup est maintenant:
-- preparing -> ready_pickup -> arrived -> completed
