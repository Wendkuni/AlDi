-- ============================================
-- Migration: Support Requests & User Profile Updates
-- ============================================

-- 1. Ajouter la colonne cnib_number à la table users
ALTER TABLE users ADD COLUMN IF NOT EXISTS cnib_number TEXT;
COMMENT ON COLUMN users.cnib_number IS 'Numéro CNIB de l''utilisateur pour vérification d''identité';

-- 2. Créer la table des demandes de support
CREATE TABLE IF NOT EXISTS support_requests (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  user_name TEXT NOT NULL,
  user_email TEXT,
  user_phone TEXT,
  category TEXT NOT NULL,
  subject TEXT NOT NULL,
  message TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  admin_id UUID REFERENCES users(id),
  admin_response TEXT,
  responded_at TIMESTAMP WITH TIME ZONE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  
  CONSTRAINT status_check CHECK (status IN ('pending', 'in_progress', 'resolved', 'closed'))
);

-- Index pour les performances
CREATE INDEX IF NOT EXISTS idx_support_requests_user_id ON support_requests(user_id);
CREATE INDEX IF NOT EXISTS idx_support_requests_status ON support_requests(status);
CREATE INDEX IF NOT EXISTS idx_support_requests_created_at ON support_requests(created_at DESC);

-- Activer RLS
ALTER TABLE support_requests ENABLE ROW LEVEL SECURITY;

-- Policies pour support_requests
-- Les utilisateurs peuvent voir leurs propres demandes
CREATE POLICY "Users can view own support requests" 
  ON support_requests FOR SELECT 
  USING (auth.uid() = user_id);

-- Les utilisateurs peuvent créer des demandes
CREATE POLICY "Users can create support requests" 
  ON support_requests FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

-- Les administrateurs peuvent voir toutes les demandes
CREATE POLICY "Admins can view all support requests" 
  ON support_requests FOR SELECT 
  USING (
    EXISTS (
      SELECT 1 FROM users 
      WHERE id = auth.uid() 
      AND user_type = 'admin'
    )
  );

-- Les administrateurs peuvent mettre à jour les demandes
CREATE POLICY "Admins can update support requests" 
  ON support_requests FOR UPDATE 
  USING (
    EXISTS (
      SELECT 1 FROM users 
      WHERE id = auth.uid() 
      AND user_type = 'admin'
    )
  );

-- 3. Ajouter la notification pour les arrivées de livreur/client
-- Fonction pour envoyer une notification quand le livreur arrive
CREATE OR REPLACE FUNCTION notify_delivery_arrival()
RETURNS TRIGGER AS $$
BEGIN
  -- Si le statut passe à 'at_delivery' (livreur arrivé chez le client)
  IF NEW.status = 'at_delivery' AND OLD.status != 'at_delivery' THEN
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      o.customer_id,
      'delivery_arrived',
      'Livreur arrivé',
      'Votre livreur est arrivé à votre adresse de livraison',
      jsonb_build_object('order_id', o.id, 'assignment_id', NEW.id)
    FROM orders o
    WHERE o.id = NEW.order_id;
  END IF;
  
  -- Si le statut passe à 'at_pickup' (client arrivé pour retrait)
  IF NEW.status = 'at_pickup' AND OLD.status != 'at_pickup' THEN
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      o.vendor_id,
      'client_arrived',
      'Client arrivé',
      'Un client est arrivé pour retirer sa commande',
      jsonb_build_object('order_id', o.id, 'assignment_id', NEW.id)
    FROM orders o
    WHERE o.id = NEW.order_id;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les notifications de livraison
DROP TRIGGER IF EXISTS trigger_delivery_arrival_notification ON delivery_assignments;
CREATE TRIGGER trigger_delivery_arrival_notification
  AFTER UPDATE ON delivery_assignments
  FOR EACH ROW
  EXECUTE FUNCTION notify_delivery_arrival();

-- 4. Fonction pour notifier les nouveaux produits
CREATE OR REPLACE FUNCTION notify_new_product()
RETURNS TRIGGER AS $$
BEGIN
  -- Notifier tous les utilisateurs abonnés aux nouveaux produits
  -- On peut personnaliser pour notifier seulement les followers de la boutique
  INSERT INTO notifications (user_id, type, title, message, data)
  SELECT 
    sf.user_id,
    'new_product',
    'Nouveau produit',
    NEW.name || ' est maintenant disponible dans une boutique que vous suivez',
    jsonb_build_object('product_id', NEW.id, 'shop_id', NEW.shop_id)
  FROM shop_followers sf
  WHERE sf.shop_id = NEW.shop_id;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 5. Fonction pour notifier les ventes flash
CREATE OR REPLACE FUNCTION notify_flash_sale()
RETURNS TRIGGER AS $$
BEGIN
  -- Si un produit a une remise > 30%, c'est considéré comme une vente flash
  IF NEW.discount >= 30 AND (OLD.discount IS NULL OR OLD.discount < 30) THEN
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      sf.user_id,
      'flash_sale',
      '🔥 Vente Flash!',
      NEW.name || ' est en promo à -' || NEW.discount || '%',
      jsonb_build_object('product_id', NEW.id, 'discount', NEW.discount)
    FROM shop_followers sf
    WHERE sf.shop_id = NEW.shop_id;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 6. Fonction pour notifier les lives en cours
CREATE OR REPLACE FUNCTION notify_live_started()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status = 'live' AND (OLD.status IS NULL OR OLD.status != 'live') THEN
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      sf.user_id,
      'live_stream',
      '🔴 Live en cours',
      (SELECT s.name FROM shops s WHERE s.id = NEW.shop_id) || ' est en live maintenant!',
      jsonb_build_object('live_id', NEW.id, 'shop_id', NEW.shop_id)
    FROM shop_followers sf
    WHERE sf.shop_id = NEW.shop_id;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Note: Créer la table shop_followers si elle n'existe pas
CREATE TABLE IF NOT EXISTS shop_followers (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  shop_id UUID REFERENCES shops(id) ON DELETE CASCADE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(user_id, shop_id)
);

CREATE INDEX IF NOT EXISTS idx_shop_followers_user_id ON shop_followers(user_id);
CREATE INDEX IF NOT EXISTS idx_shop_followers_shop_id ON shop_followers(shop_id);

ALTER TABLE shop_followers ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users can view own follows" 
  ON shop_followers FOR SELECT 
  USING (auth.uid() = user_id);

CREATE POLICY "Users can follow shops" 
  ON shop_followers FOR INSERT 
  WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can unfollow shops" 
  ON shop_followers FOR DELETE 
  USING (auth.uid() = user_id);

SELECT 'Migration completed successfully!' as status;
