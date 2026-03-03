-- ============================================
-- SETUP LIVE_VIEWERS ET SYSTÈME DE PUBLICITÉS
-- À exécuter dans Supabase SQL Editor
-- ============================================

-- =============================================
-- 1. TABLE LIVE_VIEWERS (pour l'historique des lives)
-- =============================================
CREATE TABLE IF NOT EXISTS live_viewers (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  live_id UUID NOT NULL REFERENCES live_streams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  left_at TIMESTAMPTZ,
  watch_duration_seconds INTEGER DEFAULT 0,
  watched_replay BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(live_id, user_id)
);

-- Index pour performance
CREATE INDEX IF NOT EXISTS idx_live_viewers_user ON live_viewers(user_id);
CREATE INDEX IF NOT EXISTS idx_live_viewers_live ON live_viewers(live_id);
CREATE INDEX IF NOT EXISTS idx_live_viewers_duration ON live_viewers(watch_duration_seconds);

-- RLS pour live_viewers
ALTER TABLE live_viewers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users can view their own viewing history" ON live_viewers;
CREATE POLICY "Users can view their own viewing history"
  ON live_viewers FOR SELECT
  USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users can manage their viewing records" ON live_viewers;
CREATE POLICY "Users can manage their viewing records"
  ON live_viewers FOR ALL
  USING (auth.uid() = user_id);

-- =============================================
-- 2. TABLE ADS (Publicités)
-- =============================================
CREATE TABLE IF NOT EXISTS ads (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  -- Info annonceur
  advertiser_name VARCHAR(255) NOT NULL,
  advertiser_email VARCHAR(255),
  advertiser_phone VARCHAR(50),
  
  -- Contenu de la pub
  title VARCHAR(255) NOT NULL,
  description TEXT,
  image_url TEXT NOT NULL,
  link_url TEXT, -- URL de redirection au clic
  
  -- Placement (où afficher la pub)
  placement VARCHAR(50) NOT NULL DEFAULT 'home_banner', -- home_banner, products_page, checkout, etc.
  
  -- Durée de la campagne
  starts_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  ends_at TIMESTAMPTZ NOT NULL,
  
  -- Budget et prix
  price_per_day DECIMAL(10,2) DEFAULT 0, -- Prix par jour
  total_price DECIMAL(10,2) DEFAULT 0, -- Prix total payé
  
  -- Ciblage (optionnel)
  target_categories TEXT[], -- Ex: ['Électronique', 'Mode']
  target_cities TEXT[], -- Ex: ['Ouagadougou', 'Bobo-Dioulasso']
  
  -- Stats
  impressions INTEGER DEFAULT 0, -- Nombre d'affichages
  clicks INTEGER DEFAULT 0, -- Nombre de clics
  
  -- État
  is_active BOOLEAN DEFAULT TRUE,
  is_approved BOOLEAN DEFAULT FALSE, -- Admin doit approuver
  
  -- Métadonnées
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Index pour les pubs
CREATE INDEX IF NOT EXISTS idx_ads_placement ON ads(placement);
CREATE INDEX IF NOT EXISTS idx_ads_active ON ads(is_active, is_approved);
CREATE INDEX IF NOT EXISTS idx_ads_dates ON ads(starts_at, ends_at);

-- RLS pour ads
ALTER TABLE ads ENABLE ROW LEVEL SECURITY;

-- Tout le monde peut voir les pubs actives et approuvées
DROP POLICY IF EXISTS "Anyone can view active approved ads" ON ads;
CREATE POLICY "Anyone can view active approved ads"
  ON ads FOR SELECT
  USING (is_active = true AND is_approved = true AND NOW() BETWEEN starts_at AND ends_at);

-- Seuls les admins peuvent gérer les pubs
DROP POLICY IF EXISTS "Admins can manage ads" ON ads;
CREATE POLICY "Admins can manage ads"
  ON ads FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM users 
      WHERE users.id = auth.uid() 
      AND users.user_type IN ('admin', 'super_admin')
    )
  );

-- =============================================
-- 3. TABLE AD_REQUESTS (Demandes de pub)
-- =============================================
CREATE TABLE IF NOT EXISTS ad_requests (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  
  -- Info demandeur
  requester_name VARCHAR(255) NOT NULL,
  requester_email VARCHAR(255) NOT NULL,
  requester_phone VARCHAR(50) NOT NULL,
  company_name VARCHAR(255),
  
  -- Détails de la demande
  placement VARCHAR(50) NOT NULL,
  duration_days INTEGER NOT NULL DEFAULT 7,
  message TEXT,
  
  -- Budget proposé
  budget_proposed DECIMAL(10,2),
  
  -- Statut
  status VARCHAR(20) DEFAULT 'pending', -- pending, approved, rejected, completed
  admin_notes TEXT,
  
  -- Dates
  created_at TIMESTAMPTZ DEFAULT NOW(),
  processed_at TIMESTAMPTZ
);

-- RLS
ALTER TABLE ad_requests ENABLE ROW LEVEL SECURITY;

-- Tout le monde peut créer une demande
DROP POLICY IF EXISTS "Anyone can create ad request" ON ad_requests;
CREATE POLICY "Anyone can create ad request"
  ON ad_requests FOR INSERT
  WITH CHECK (true);

-- Admins peuvent tout voir
DROP POLICY IF EXISTS "Admins can manage ad requests" ON ad_requests;
CREATE POLICY "Admins can manage ad requests"
  ON ad_requests FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM users 
      WHERE users.id = auth.uid() 
      AND users.user_type IN ('admin', 'super_admin')
    )
  );

-- =============================================
-- 4. FONCTION POUR INCRÉMENTER LES STATS
-- =============================================

-- Incrémenter les impressions
CREATE OR REPLACE FUNCTION increment_ad_impressions(ad_id UUID)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE ads SET impressions = impressions + 1 WHERE id = ad_id;
END;
$$;

-- Incrémenter les clics
CREATE OR REPLACE FUNCTION increment_ad_clicks(ad_id UUID)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
BEGIN
  UPDATE ads SET clicks = clicks + 1 WHERE id = ad_id;
END;
$$;

-- =============================================
-- 5. EXEMPLES DE PUBS DE TEST
-- =============================================
-- Décommentez pour insérer des pubs de test

/*
INSERT INTO ads (
  advertiser_name,
  title,
  description,
  image_url,
  link_url,
  placement,
  starts_at,
  ends_at,
  is_active,
  is_approved
) VALUES 
(
  'Orange Burkina',
  'Nouveau forfait Internet',
  'Profitez de 10 Go pour 5000 FCFA',
  'https://placehold.co/600x200/FF6600/FFFFFF?text=Orange+Forfait',
  'https://orange.bf',
  'home_banner',
  NOW(),
  NOW() + INTERVAL '30 days',
  true,
  true
),
(
  'Moov Africa',
  'Promo Noël',
  '50% sur tous les forfaits',
  'https://placehold.co/600x200/0066CC/FFFFFF?text=Moov+Promo',
  'https://moov-africa.bf',
  'home_banner',
  NOW(),
  NOW() + INTERVAL '15 days',
  true,
  true
);
*/

-- =============================================
-- VÉRIFICATION
-- =============================================
SELECT 'Tables créées avec succès!' AS status;
SELECT table_name FROM information_schema.tables 
WHERE table_schema = 'public' 
AND table_name IN ('live_viewers', 'ads', 'ad_requests');
