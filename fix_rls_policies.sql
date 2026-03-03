-- ============================================
-- Script pour corriger les politiques RLS
-- et ajouter les tables manquantes
-- ============================================

-- ===========================================
-- 1. CORRIGER RLS SUR PAYMENTS
-- ===========================================

-- Supprimer les anciennes politiques
DROP POLICY IF EXISTS "Users can view their payments" ON payments;
DROP POLICY IF EXISTS "Users can insert their payments" ON payments;
DROP POLICY IF EXISTS "Users can create payments" ON payments;

-- Les utilisateurs peuvent voir leurs propres paiements
CREATE POLICY "Users can view their payments"
ON payments FOR SELECT
USING (user_id = auth.uid());

-- Les utilisateurs peuvent créer des paiements pour eux-mêmes
CREATE POLICY "Users can create payments"
ON payments FOR INSERT
WITH CHECK (user_id = auth.uid());

-- ===========================================
-- 2. CORRIGER RLS SUR ORDER_ITEMS
-- ===========================================

-- Activer RLS si pas déjà fait
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;

-- Supprimer les anciennes politiques
DROP POLICY IF EXISTS "Users can view their order items" ON order_items;
DROP POLICY IF EXISTS "Users can insert order items" ON order_items;

-- Les utilisateurs peuvent voir les items de leurs commandes
CREATE POLICY "Users can view their order items"
ON order_items FOR SELECT
USING (
    order_id IN (SELECT id FROM orders WHERE customer_id = auth.uid())
);

-- Les utilisateurs peuvent créer des items pour leurs commandes
CREATE POLICY "Users can insert order items"
ON order_items FOR INSERT
WITH CHECK (
    order_id IN (SELECT id FROM orders WHERE customer_id = auth.uid())
);

-- ===========================================
-- 3. CORRIGER RLS SUR FLASH_SALES (table existe déjà)
-- ===========================================

-- La table flash_sales existe déjà avec le schéma de gamification_setup.sql
-- Elle utilise 'status' au lieu de 'is_active'

ALTER TABLE flash_sales ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view flash sales" ON flash_sales;
DROP POLICY IF EXISTS "Anyone can view active flash sales" ON flash_sales;
CREATE POLICY "Anyone can view flash sales"
ON flash_sales FOR SELECT
USING (true);

DROP POLICY IF EXISTS "Vendors can manage their flash sales" ON flash_sales;
CREATE POLICY "Vendors can manage their flash sales"
ON flash_sales FOR ALL
USING (vendor_id = auth.uid());

-- ===========================================
-- 4. CORRIGER RLS SUR LIVE_STREAMS (table existe déjà)
-- ===========================================

-- La table live_streams existe déjà avec is_live (boolean) au lieu de status
-- Colonnes existantes: id, vendor_id, shop_id, title, description, thumbnail_url,
-- stream_url, replay_url, is_live, viewer_count, started_at, ended_at, 
-- replay_enabled, duration_seconds, created_at

-- Index
CREATE INDEX IF NOT EXISTS idx_live_streams_is_live ON live_streams(is_live);
CREATE INDEX IF NOT EXISTS idx_live_streams_vendor ON live_streams(vendor_id);

-- RLS
ALTER TABLE live_streams ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can view live streams" ON live_streams;
CREATE POLICY "Anyone can view live streams"
ON live_streams FOR SELECT
USING (true);

DROP POLICY IF EXISTS "Vendors can manage their streams" ON live_streams;
CREATE POLICY "Vendors can manage their streams"
ON live_streams FOR ALL
USING (vendor_id = auth.uid());

-- ===========================================
-- 5. VÉRIFICATION
-- ===========================================

SELECT 'Tables created/updated successfully!' as message;

-- Vérifier que les politiques sont en place
SELECT schemaname, tablename, policyname 
FROM pg_policies 
WHERE tablename IN ('payments', 'order_items', 'flash_sales', 'live_streams')
ORDER BY tablename, policyname;
