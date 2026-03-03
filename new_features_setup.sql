-- ============================================
-- YIIKA Marketplace - Nouvelles Tables
-- ============================================
-- Script pour les fonctionnalités avancées:
-- - Vendeurs
-- - Notifications temps réel
-- - Chat/Messagerie
-- - Avis et notes produits
-- ============================================

-- ============================================
-- 1. TABLE: vendors
-- Stocke les informations des vendeurs
-- ============================================
CREATE TABLE IF NOT EXISTS vendors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  shop_name VARCHAR(255) NOT NULL,
  description TEXT,
  phone VARCHAR(20),
  address TEXT,
  siret VARCHAR(50),
  logo_url TEXT,
  cover_url TEXT,
  id_document_url TEXT NOT NULL,
  business_document_url TEXT NOT NULL,
  is_approved BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(user_id)
);

CREATE INDEX IF NOT EXISTS idx_vendors_user_id ON vendors(user_id);
CREATE INDEX IF NOT EXISTS idx_vendors_is_approved ON vendors(is_approved);

-- ============================================
-- 2. TABLE: notifications
-- Système de notifications temps réel
-- ============================================
CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title VARCHAR(255) NOT NULL,
  message TEXT NOT NULL,
  type VARCHAR(50) NOT NULL,
  data JSONB,
  is_read BOOLEAN DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_user_id ON notifications(user_id);
CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON notifications(is_read);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON notifications(created_at DESC);

-- ============================================
-- 3. TABLE: conversations
-- Gère les conversations entre utilisateurs
-- ============================================
CREATE TABLE IF NOT EXISTS conversations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user1_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user2_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  last_message TEXT,
  last_message_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  CONSTRAINT different_users CHECK (user1_id != user2_id),
  CONSTRAINT ordered_users CHECK (user1_id < user2_id)
);

CREATE INDEX IF NOT EXISTS idx_conversations_user1 ON conversations(user1_id);
CREATE INDEX IF NOT EXISTS idx_conversations_user2 ON conversations(user2_id);
CREATE INDEX IF NOT EXISTS idx_conversations_last_message_at ON conversations(last_message_at DESC);

-- ============================================
-- 4. TABLE: messages
-- Stocke tous les messages du chat
-- ============================================
CREATE TABLE IF NOT EXISTS messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  content TEXT NOT NULL,
  image_url TEXT,
  is_read BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_messages_conversation_id ON messages(conversation_id);
CREATE INDEX IF NOT EXISTS idx_messages_sender_id ON messages(sender_id);
CREATE INDEX IF NOT EXISTS idx_messages_created_at ON messages(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_messages_is_read ON messages(is_read) WHERE is_read = FALSE;

-- ============================================
-- 5. TABLE: product_reviews
-- Avis et notes des produits
-- ============================================
CREATE TABLE IF NOT EXISTS product_reviews (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  product_id UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  rating INTEGER NOT NULL CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(product_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_reviews_product_id ON product_reviews(product_id);
CREATE INDEX IF NOT EXISTS idx_reviews_user_id ON product_reviews(user_id);
CREATE INDEX IF NOT EXISTS idx_reviews_rating ON product_reviews(rating);
CREATE INDEX IF NOT EXISTS idx_reviews_created_at ON product_reviews(created_at DESC);

-- ============================================
-- 6. TRIGGERS
-- ============================================

CREATE OR REPLACE FUNCTION update_vendors_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER vendors_updated_at_trigger
BEFORE UPDATE ON vendors
FOR EACH ROW
EXECUTE FUNCTION update_vendors_updated_at();

CREATE OR REPLACE FUNCTION update_reviews_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER reviews_updated_at_trigger
BEFORE UPDATE ON product_reviews
FOR EACH ROW
EXECUTE FUNCTION update_reviews_updated_at();

-- ============================================
-- 7. ROW LEVEL SECURITY
-- ============================================

ALTER TABLE vendors ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE conversations ENABLE ROW LEVEL SECURITY;
ALTER TABLE messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE product_reviews ENABLE ROW LEVEL SECURITY;

-- Policies vendors
CREATE POLICY "Vendors visibles par tous" ON vendors FOR SELECT USING (true);
CREATE POLICY "Créer profil vendeur" ON vendors FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Modifier son profil vendeur" ON vendors FOR UPDATE USING (auth.uid() = user_id);

-- Policies notifications
CREATE POLICY "Voir ses notifications" ON notifications FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Créer notifications" ON notifications FOR INSERT WITH CHECK (true);
CREATE POLICY "Modifier ses notifications" ON notifications FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Supprimer ses notifications" ON notifications FOR DELETE USING (auth.uid() = user_id);

-- Policies conversations
CREATE POLICY "Voir ses conversations" ON conversations FOR SELECT 
  USING (auth.uid() = user1_id OR auth.uid() = user2_id);
CREATE POLICY "Créer conversation" ON conversations FOR INSERT 
  WITH CHECK (auth.uid() = user1_id OR auth.uid() = user2_id);
CREATE POLICY "Modifier conversation" ON conversations FOR UPDATE 
  USING (auth.uid() = user1_id OR auth.uid() = user2_id);

-- Policies messages
CREATE POLICY "Voir messages conversation" ON messages FOR SELECT 
  USING (EXISTS (
    SELECT 1 FROM conversations
    WHERE conversations.id = messages.conversation_id
    AND (conversations.user1_id = auth.uid() OR conversations.user2_id = auth.uid())
  ));
CREATE POLICY "Envoyer message" ON messages FOR INSERT 
  WITH CHECK (auth.uid() = sender_id AND EXISTS (
    SELECT 1 FROM conversations
    WHERE conversations.id = conversation_id
    AND (conversations.user1_id = auth.uid() OR conversations.user2_id = auth.uid())
  ));
CREATE POLICY "Marquer message lu" ON messages FOR UPDATE 
  USING (EXISTS (
    SELECT 1 FROM conversations
    WHERE conversations.id = messages.conversation_id
    AND (conversations.user1_id = auth.uid() OR conversations.user2_id = auth.uid())
    AND auth.uid() != messages.sender_id
  ));

-- Policies reviews
CREATE POLICY "Voir tous les avis" ON product_reviews FOR SELECT USING (true);
CREATE POLICY "Créer son avis" ON product_reviews FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Modifier son avis" ON product_reviews FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "Supprimer son avis" ON product_reviews FOR DELETE USING (auth.uid() = user_id);

-- ============================================
-- 8. FUNCTION: get_top_products
-- ============================================

CREATE OR REPLACE FUNCTION get_top_products(vendor_user_id UUID, limit_count INT DEFAULT 5)
RETURNS TABLE (
  product_id UUID,
  product_name VARCHAR,
  total_sold BIGINT,
  revenue NUMERIC
) AS $$
BEGIN
  RETURN QUERY
  SELECT 
    p.id,
    p.name,
    COUNT(oi.id) as total_sold,
    SUM(oi.quantity * oi.price) as revenue
  FROM products p
  INNER JOIN order_items oi ON p.id = oi.product_id
  INNER JOIN orders o ON oi.order_id = o.id
  WHERE p.vendor_id = (SELECT id FROM vendors WHERE user_id = vendor_user_id)
    AND o.status = 'delivered'
  GROUP BY p.id, p.name
  ORDER BY total_sold DESC
  LIMIT limit_count;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================
-- INSTRUCTIONS :
-- ============================================
-- 1. Exécuter ce script dans SQL Editor de Supabase
-- 2. Créer les buckets Storage :
--    - vendor-documents (privé, 10MB max, image/* + pdf)
--    - products (public, 5MB max, image/*)
-- 3. Activer Realtime sur :
--    - notifications
--    - messages
-- ============================================
