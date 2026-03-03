-- Migration pour ajouter les nouveaux statuts de commande
-- Permet un suivi plus détaillé du circuit de commande

-- 1. Supprimer l'ancienne contrainte
ALTER TABLE orders DROP CONSTRAINT IF EXISTS order_status_check;

-- 2. Ajouter la nouvelle contrainte avec tous les statuts
ALTER TABLE orders ADD CONSTRAINT order_status_check CHECK (
  status IN (
    'pending',      -- En attente (nouvelle commande)
    'confirmed',    -- Confirmé par le vendeur
    'preparing',    -- En préparation
    'ready_pickup', -- Prêt pour retrait (pickup)
    'shipped',      -- En cours de livraison
    'delivered',    -- Livré / Retiré par le client (en attente de confirmation)
    'completed',    -- Terminé (confirmé par le client)
    'cancelled',    -- Annulé
    'expired',      -- Expiré (délai dépassé)
    'refunded'      -- Remboursé
  )
);

-- 3. Ajouter les colonnes pour les preuves de livraison/retrait
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_code VARCHAR(10);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS pickup_code_scanned_at TIMESTAMP WITH TIME ZONE;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_proof_photo TEXT;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_gps_lat DOUBLE PRECISION;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_gps_lng DOUBLE PRECISION;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivered_at TIMESTAMP WITH TIME ZONE;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS completed_at TIMESTAMP WITH TIME ZONE;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS auto_confirmed BOOLEAN DEFAULT FALSE;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS confirmation_deadline TIMESTAMP WITH TIME ZONE;

-- 4. Ajouter des commentaires explicatifs
COMMENT ON COLUMN orders.status IS 'Statut de la commande: pending, confirmed, preparing, ready_pickup, shipped, delivered, completed, cancelled, expired, refunded';
COMMENT ON COLUMN orders.pickup_code IS 'Code QR unique pour le retrait en boutique';
COMMENT ON COLUMN orders.pickup_code_scanned_at IS 'Date/heure du scan du QR code';
COMMENT ON COLUMN orders.delivery_proof_photo IS 'URL de la photo de preuve de livraison';
COMMENT ON COLUMN orders.delivery_gps_lat IS 'Latitude GPS de la livraison';
COMMENT ON COLUMN orders.delivery_gps_lng IS 'Longitude GPS de la livraison';
COMMENT ON COLUMN orders.delivered_at IS 'Date/heure de la livraison/retrait';
COMMENT ON COLUMN orders.completed_at IS 'Date/heure de la confirmation client';
COMMENT ON COLUMN orders.auto_confirmed IS 'Si la commande a été auto-confirmée après 72h';
COMMENT ON COLUMN orders.confirmation_deadline IS 'Date limite pour confirmation client (72h après livraison)';

-- 5. Créer une fonction pour obtenir le libellé du statut
CREATE OR REPLACE FUNCTION get_order_status_label(p_status TEXT)
RETURNS TEXT AS $$
BEGIN
  RETURN CASE p_status
    WHEN 'pending' THEN 'En attente'
    WHEN 'confirmed' THEN 'Confirmé'
    WHEN 'preparing' THEN 'En préparation'
    WHEN 'ready_pickup' THEN 'Prêt pour retrait'
    WHEN 'shipped' THEN 'En livraison'
    WHEN 'delivered' THEN 'Livré'
    WHEN 'completed' THEN 'Terminé'
    WHEN 'cancelled' THEN 'Annulé'
    WHEN 'expired' THEN 'Expiré'
    WHEN 'refunded' THEN 'Remboursé'
    ELSE p_status
  END;
END;
$$ LANGUAGE plpgsql;

-- 6. Fonction pour générer un code de retrait unique
CREATE OR REPLACE FUNCTION generate_pickup_code()
RETURNS TEXT AS $$
DECLARE
  chars TEXT := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  result TEXT := '';
  i INTEGER;
BEGIN
  FOR i IN 1..6 LOOP
    result := result || substr(chars, floor(random() * length(chars) + 1)::int, 1);
  END LOOP;
  RETURN result;
END;
$$ LANGUAGE plpgsql;

-- 7. Trigger pour générer automatiquement le code de retrait pour les commandes pickup
CREATE OR REPLACE FUNCTION auto_generate_pickup_code()
RETURNS TRIGGER AS $$
BEGIN
  -- Générer un code seulement pour les commandes pickup sans code
  IF NEW.delivery_mode = 'pickup' AND NEW.pickup_code IS NULL THEN
    NEW.pickup_code := generate_pickup_code();
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_auto_pickup_code ON orders;
CREATE TRIGGER trigger_auto_pickup_code
  BEFORE INSERT ON orders
  FOR EACH ROW
  EXECUTE FUNCTION auto_generate_pickup_code();

-- 8. Trigger pour définir la deadline de confirmation lors de la livraison
CREATE OR REPLACE FUNCTION set_confirmation_deadline()
RETURNS TRIGGER AS $$
BEGIN
  -- Quand le statut passe à 'delivered', définir la deadline à 72h
  IF NEW.status = 'delivered' AND OLD.status != 'delivered' THEN
    NEW.delivered_at := NOW();
    NEW.confirmation_deadline := NOW() + INTERVAL '72 hours';
  END IF;
  
  -- Quand le statut passe à 'completed', enregistrer la date
  IF NEW.status = 'completed' AND OLD.status != 'completed' THEN
    NEW.completed_at := NOW();
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trigger_confirmation_deadline ON orders;
CREATE TRIGGER trigger_confirmation_deadline
  BEFORE UPDATE ON orders
  FOR EACH ROW
  EXECUTE FUNCTION set_confirmation_deadline();

-- 9. Fonction pour auto-confirmer les commandes après 72h
CREATE OR REPLACE FUNCTION auto_confirm_expired_orders()
RETURNS INTEGER AS $$
DECLARE
  confirmed_count INTEGER;
BEGIN
  UPDATE orders
  SET 
    status = 'completed',
    auto_confirmed = TRUE,
    completed_at = NOW()
  WHERE 
    status = 'delivered'
    AND confirmation_deadline < NOW()
    AND auto_confirmed = FALSE;
  
  GET DIAGNOSTICS confirmed_count = ROW_COUNT;
  
  -- Libérer les paiements escrow pour ces commandes
  PERFORM release_escrow_payment(id, 'Auto-confirmé après 72h sans réponse')
  FROM orders
  WHERE status = 'completed' AND auto_confirmed = TRUE AND completed_at > NOW() - INTERVAL '1 minute';
  
  RETURN confirmed_count;
END;
$$ LANGUAGE plpgsql;

-- 10. Vue pour afficher les commandes avec les libellés de statut
CREATE OR REPLACE VIEW orders_with_status_labels AS
SELECT 
  o.*,
  get_order_status_label(o.status) as status_label,
  CASE o.delivery_mode
    WHEN 'pickup' THEN 'Retrait en boutique'
    WHEN 'vendor_delivery' THEN 'Livraison vendeur'
    WHEN 'aldi_delivery' THEN 'Livreur AlDi'
    ELSE 'Livraison'
  END as delivery_mode_label,
  CASE 
    WHEN o.status = 'delivered' AND o.confirmation_deadline IS NOT NULL 
    THEN EXTRACT(EPOCH FROM (o.confirmation_deadline - NOW())) / 3600
    ELSE NULL
  END as hours_until_auto_confirm
FROM orders o;

-- 11. Index pour améliorer les performances
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_status_updated ON orders(status, updated_at);
CREATE INDEX IF NOT EXISTS idx_orders_pickup_code ON orders(pickup_code) WHERE pickup_code IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_orders_confirmation_deadline ON orders(confirmation_deadline) WHERE status = 'delivered';

COMMENT ON TABLE orders IS 'Table des commandes avec circuit de statut complet et preuves de livraison';
