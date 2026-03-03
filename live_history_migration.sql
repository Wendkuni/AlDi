-- ============================================
-- YIIKA Marketplace - Historique des Lives
-- ============================================
-- Fonctionnalité : Lives manqués / Regardés / En cours
-- Avec option de replay
-- ============================================

-- 1. Ajouter les colonnes de replay à live_streams
ALTER TABLE live_streams ADD COLUMN IF NOT EXISTS replay_enabled BOOLEAN DEFAULT FALSE;
ALTER TABLE live_streams ADD COLUMN IF NOT EXISTS replay_url TEXT;
ALTER TABLE live_streams ADD COLUMN IF NOT EXISTS duration_seconds INTEGER;
ALTER TABLE live_streams ADD COLUMN IF NOT EXISTS shop_id UUID REFERENCES shops(id) ON DELETE CASCADE;

-- Commentaires
COMMENT ON COLUMN live_streams.replay_enabled IS 'Si le vendeur a activé le replay';
COMMENT ON COLUMN live_streams.replay_url IS 'URL du replay vidéo';
COMMENT ON COLUMN live_streams.duration_seconds IS 'Durée du live en secondes';
COMMENT ON COLUMN live_streams.shop_id IS 'Boutique associée au live';

-- 2. Table des spectateurs de live (qui a regardé quoi)
CREATE TABLE IF NOT EXISTS live_viewers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  live_id UUID NOT NULL REFERENCES live_streams(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  joined_at TIMESTAMPTZ DEFAULT NOW(),
  left_at TIMESTAMPTZ,
  watch_duration_seconds INTEGER DEFAULT 0,
  watched_replay BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  
  UNIQUE(live_id, user_id)
);

-- Index pour les recherches rapides
CREATE INDEX IF NOT EXISTS idx_live_viewers_user ON live_viewers(user_id);
CREATE INDEX IF NOT EXISTS idx_live_viewers_live ON live_viewers(live_id);

-- 3. Vue pour obtenir les lives avec leur statut pour un utilisateur
CREATE OR REPLACE VIEW user_live_status AS
SELECT 
  ls.id,
  ls.vendor_id,
  ls.shop_id,
  ls.title,
  ls.description,
  ls.thumbnail_url,
  ls.stream_url,
  ls.replay_url,
  ls.replay_enabled,
  ls.is_live,
  ls.viewer_count,
  ls.started_at,
  ls.ended_at,
  ls.duration_seconds,
  ls.created_at,
  u.full_name as vendor_name,
  s.name as shop_name,
  s.logo_url as shop_logo,
  s.is_certified as shop_is_certified
FROM live_streams ls
LEFT JOIN users u ON ls.vendor_id = u.id
LEFT JOIN shops s ON ls.shop_id = s.id;

-- 4. Fonction pour obtenir le statut d'un live pour un utilisateur
-- 'live' = en direct maintenant
-- 'watched' = l'utilisateur a regardé
-- 'missed' = l'utilisateur a manqué (terminé et pas regardé)
CREATE OR REPLACE FUNCTION get_user_live_status(p_live_id UUID, p_user_id UUID)
RETURNS TEXT AS $$
DECLARE
  v_is_live BOOLEAN;
  v_ended_at TIMESTAMPTZ;
  v_watched BOOLEAN;
BEGIN
  -- Récupérer les infos du live
  SELECT is_live, ended_at INTO v_is_live, v_ended_at
  FROM live_streams WHERE id = p_live_id;
  
  -- Si le live est en cours
  IF v_is_live = TRUE THEN
    RETURN 'live';
  END IF;
  
  -- Vérifier si l'utilisateur a regardé
  SELECT EXISTS (
    SELECT 1 FROM live_viewers 
    WHERE live_id = p_live_id 
    AND user_id = p_user_id
    AND (watch_duration_seconds > 30 OR watched_replay = TRUE)
  ) INTO v_watched;
  
  IF v_watched THEN
    RETURN 'watched';
  ELSE
    RETURN 'missed';
  END IF;
END;
$$ LANGUAGE plpgsql;

-- 5. Fonction pour enregistrer quand un utilisateur rejoint un live
CREATE OR REPLACE FUNCTION join_live_stream(p_live_id UUID, p_user_id UUID)
RETURNS UUID AS $$
DECLARE
  v_viewer_id UUID;
BEGIN
  INSERT INTO live_viewers (live_id, user_id, joined_at)
  VALUES (p_live_id, p_user_id, NOW())
  ON CONFLICT (live_id, user_id) 
  DO UPDATE SET joined_at = NOW(), left_at = NULL
  RETURNING id INTO v_viewer_id;
  
  -- Incrémenter le compteur de viewers
  UPDATE live_streams SET viewer_count = viewer_count + 1 WHERE id = p_live_id;
  
  RETURN v_viewer_id;
END;
$$ LANGUAGE plpgsql;

-- 6. Fonction pour enregistrer quand un utilisateur quitte un live
CREATE OR REPLACE FUNCTION leave_live_stream(p_live_id UUID, p_user_id UUID)
RETURNS VOID AS $$
BEGIN
  UPDATE live_viewers 
  SET 
    left_at = NOW(),
    watch_duration_seconds = EXTRACT(EPOCH FROM (NOW() - joined_at))::INTEGER
  WHERE live_id = p_live_id AND user_id = p_user_id;
  
  -- Décrémenter le compteur de viewers
  UPDATE live_streams 
  SET viewer_count = GREATEST(0, viewer_count - 1) 
  WHERE id = p_live_id;
END;
$$ LANGUAGE plpgsql;

-- 7. Fonction pour marquer un replay comme regardé
CREATE OR REPLACE FUNCTION mark_replay_watched(p_live_id UUID, p_user_id UUID)
RETURNS VOID AS $$
BEGIN
  INSERT INTO live_viewers (live_id, user_id, watched_replay)
  VALUES (p_live_id, p_user_id, TRUE)
  ON CONFLICT (live_id, user_id) 
  DO UPDATE SET watched_replay = TRUE;
END;
$$ LANGUAGE plpgsql;

-- 8. RLS Policies
ALTER TABLE live_viewers ENABLE ROW LEVEL SECURITY;

-- Tout le monde peut voir les viewers (pour le compteur)
CREATE POLICY "Public can view live viewers count"
  ON live_viewers FOR SELECT
  USING (true);

-- Les utilisateurs peuvent s'ajouter/modifier eux-mêmes
CREATE POLICY "Users can manage own viewer records"
  ON live_viewers FOR ALL
  USING (auth.uid() = user_id);

-- ============================================
-- RÉSULTAT:
-- 🔴 En direct → is_live = true
-- 🟠 Manqué → is_live = false ET pas de record dans live_viewers (ou watch_duration < 30s)
-- ✅ Regardé → record dans live_viewers avec watch_duration > 30s OU watched_replay = true
-- ============================================
