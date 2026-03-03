-- ============================================
-- Migration: Push Notifications System
-- ============================================

-- Table pour stocker les tokens FCM des utilisateurs
CREATE TABLE IF NOT EXISTS user_push_tokens (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  token TEXT NOT NULL,
  device_type TEXT, -- 'android', 'ios', 'web'
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  UNIQUE(user_id, token)
);

CREATE INDEX IF NOT EXISTS idx_user_push_tokens_user_id ON user_push_tokens(user_id);

-- Table pour les logs de notifications envoyées
CREATE TABLE IF NOT EXISTS notification_logs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  type TEXT NOT NULL,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  data JSONB,
  sent_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  delivered BOOLEAN DEFAULT FALSE,
  read_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_notification_logs_user_id ON notification_logs(user_id);
CREATE INDEX IF NOT EXISTS idx_notification_logs_type ON notification_logs(type);
CREATE INDEX IF NOT EXISTS idx_notification_logs_sent_at ON notification_logs(sent_at DESC);

-- Activer RLS
ALTER TABLE user_push_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE notification_logs ENABLE ROW LEVEL SECURITY;

-- Policies pour user_push_tokens
CREATE POLICY "Users can manage own push tokens" 
  ON user_push_tokens FOR ALL 
  USING (auth.uid() = user_id);

-- Policies pour notification_logs
CREATE POLICY "Users can view own notification logs" 
  ON notification_logs FOR SELECT 
  USING (auth.uid() = user_id);

CREATE POLICY "System can create notification logs" 
  ON notification_logs FOR INSERT 
  WITH CHECK (true);

-- ============================================
-- Fonctions pour envoyer des notifications automatiques
-- ============================================

-- Fonction pour notifier les vendeurs des nouvelles commandes
CREATE OR REPLACE FUNCTION notify_vendor_new_order()
RETURNS TRIGGER AS $$
BEGIN
  -- Créer une notification pour le vendeur
  INSERT INTO notifications (user_id, type, title, message, data)
  VALUES (
    NEW.vendor_id,
    'new_order',
    '🛒 Nouvelle commande!',
    'Vous avez reçu une nouvelle commande de ' || NEW.total_amount || ' FCFA',
    jsonb_build_object('order_id', NEW.id, 'amount', NEW.total_amount)
  );
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les nouvelles commandes
DROP TRIGGER IF EXISTS trigger_notify_vendor_new_order ON orders;
CREATE TRIGGER trigger_notify_vendor_new_order
  AFTER INSERT ON orders
  FOR EACH ROW
  EXECUTE FUNCTION notify_vendor_new_order();

-- Fonction pour notifier les livreurs des livraisons disponibles
CREATE OR REPLACE FUNCTION notify_delivery_available()
RETURNS TRIGGER AS $$
BEGIN
  -- Notifier tous les livreurs actifs dans la zone
  INSERT INTO notifications (user_id, type, title, message, data)
  SELECT 
    dp.id,
    'available_delivery',
    '🚴 Nouvelle livraison disponible!',
    'Une nouvelle livraison est disponible dans votre zone',
    jsonb_build_object('assignment_id', NEW.id)
  FROM delivery_persons dp
  WHERE dp.is_active = true
  AND dp.is_available = true;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les nouvelles assignations de livraison
DROP TRIGGER IF EXISTS trigger_notify_delivery_available ON delivery_assignments;
CREATE TRIGGER trigger_notify_delivery_available
  AFTER INSERT ON delivery_assignments
  FOR EACH ROW
  WHEN (NEW.delivery_person_id IS NULL)
  EXECUTE FUNCTION notify_delivery_available();

-- Fonction pour notifier les clients des ventes flash
CREATE OR REPLACE FUNCTION notify_flash_sale()
RETURNS TRIGGER AS $$
BEGIN
  -- Si le discount passe à 30% ou plus, c'est une vente flash
  IF NEW.discount >= 30 AND (OLD.discount IS NULL OR OLD.discount < 30) THEN
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      u.id,
      'flash_sale',
      '🔥 VENTE FLASH!',
      NEW.name || ' à -' || NEW.discount || '% ! Dépêchez-vous!',
      jsonb_build_object('product_id', NEW.id, 'discount', NEW.discount, 'product_name', NEW.name)
    FROM users u
    WHERE u.user_type = 'customer'
    LIMIT 1000; -- Limiter pour éviter les surcharges
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les ventes flash
DROP TRIGGER IF EXISTS trigger_notify_flash_sale ON products;
CREATE TRIGGER trigger_notify_flash_sale
  AFTER UPDATE ON products
  FOR EACH ROW
  EXECUTE FUNCTION notify_flash_sale();

-- Fonction pour notifier les clients des lives en cours
CREATE OR REPLACE FUNCTION notify_live_started()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.is_live = true AND (OLD.is_live IS NULL OR OLD.is_live = false) THEN
    -- Notifier les followers de la boutique du vendeur
    INSERT INTO notifications (user_id, type, title, message, data)
    SELECT 
      sf.user_id,
      'live_stream',
      '🔴 LIVE EN COURS!',
      (SELECT s.name FROM shops s WHERE s.vendor_id = NEW.vendor_id LIMIT 1) || ' est en direct: ' || COALESCE(NEW.title, 'Regardez maintenant!'),
      jsonb_build_object('live_id', NEW.id, 'vendor_id', NEW.vendor_id)
    FROM shop_followers sf
    JOIN shops s ON s.id = sf.shop_id
    WHERE s.vendor_id = NEW.vendor_id;
  END IF;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les lives
DROP TRIGGER IF EXISTS trigger_notify_live_started ON live_streams;
CREATE TRIGGER trigger_notify_live_started
  AFTER UPDATE ON live_streams
  FOR EACH ROW
  EXECUTE FUNCTION notify_live_started();

-- Fonction pour notifier des nouveaux produits
CREATE OR REPLACE FUNCTION notify_new_product()
RETURNS TRIGGER AS $$
BEGIN
  -- Notifier les followers de la boutique
  INSERT INTO notifications (user_id, type, title, message, data)
  SELECT 
    sf.user_id,
    'new_product',
    '✨ Nouveau produit!',
    NEW.name || ' est maintenant disponible',
    jsonb_build_object('product_id', NEW.id, 'shop_id', NEW.shop_id, 'product_name', NEW.name)
  FROM shop_followers sf
  WHERE sf.shop_id = NEW.shop_id;
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger pour les nouveaux produits
DROP TRIGGER IF EXISTS trigger_notify_new_product ON products;
CREATE TRIGGER trigger_notify_new_product
  AFTER INSERT ON products
  FOR EACH ROW
  EXECUTE FUNCTION notify_new_product();

-- Fonction pour notifier les messages non lus (appelée périodiquement)
CREATE OR REPLACE FUNCTION check_unread_messages()
RETURNS void AS $$
DECLARE
  vendor_record RECORD;
BEGIN
  -- Pour chaque vendeur avec des messages non lus depuis plus de 5 minutes
  FOR vendor_record IN 
    SELECT 
      m.receiver_id,
      COUNT(*) as unread_count
    FROM messages m
    WHERE m.is_read = false
    AND m.created_at < NOW() - INTERVAL '5 minutes'
    GROUP BY m.receiver_id
    HAVING COUNT(*) > 0
  LOOP
    -- Vérifier si on n'a pas déjà notifié récemment
    IF NOT EXISTS (
      SELECT 1 FROM notifications 
      WHERE user_id = vendor_record.receiver_id 
      AND type = 'unread_messages_reminder'
      AND created_at > NOW() - INTERVAL '5 minutes'
    ) THEN
      INSERT INTO notifications (user_id, type, title, message, data)
      VALUES (
        vendor_record.receiver_id,
        'unread_messages_reminder',
        '💬 Messages en attente',
        'Vous avez ' || vendor_record.unread_count || ' message(s) non lu(s)',
        jsonb_build_object('count', vendor_record.unread_count)
      );
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql;

-- Fonction pour rappeler les utilisateurs inactifs
CREATE OR REPLACE FUNCTION check_inactive_users()
RETURNS void AS $$
DECLARE
  user_record RECORD;
  messages TEXT[] := ARRAY[
    'Vous nous manquez! Des offres exclusives vous attendent',
    'Hey! AlDi a plein de nouveautés depuis votre dernière visite',
    'Les vendeurs ont ajouté de super produits. Ne passez pas à côté!',
    'Votre marketplace préférée est toujours là pour vous',
    'Lives, ventes flash, nouveaux produits... Il se passe plein de choses!',
    'La communauté AlDi s''agrandit! Venez découvrir les nouvelles boutiques',
    'De nouvelles fonctionnalités et produits depuis votre dernière visite'
  ];
  random_msg TEXT;
BEGIN
  FOR user_record IN 
    SELECT id, full_name
    FROM users 
    WHERE user_type = 'customer'
    AND updated_at < NOW() - INTERVAL '7 days'
  LOOP
    -- Message aléatoire
    random_msg := messages[1 + floor(random() * array_length(messages, 1))::int];
    
    -- Vérifier si on n'a pas déjà notifié cette semaine
    IF NOT EXISTS (
      SELECT 1 FROM notifications 
      WHERE user_id = user_record.id 
      AND type = 'inactivity_reminder'
      AND created_at > NOW() - INTERVAL '7 days'
    ) THEN
      INSERT INTO notifications (user_id, type, title, message)
      VALUES (
        user_record.id,
        'inactivity_reminder',
        '👋 ' || COALESCE(user_record.full_name, 'Cher client') || ', revenez nous voir!',
        random_msg
      );
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql;

SELECT 'Push notification system migration completed!' as status;
