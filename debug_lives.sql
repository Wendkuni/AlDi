-- ============================================
-- DEBUG LIVES - Vérifier les lives existants
-- ============================================

-- 1. Vérifier tous les lives
SELECT 
    id,
    vendor_id,
    title,
    is_live,
    started_at,
    ended_at,
    viewer_count,
    created_at
FROM live_streams
ORDER BY created_at DESC
LIMIT 20;

-- 2. Vérifier si la table live_viewers existe
SELECT EXISTS (
   SELECT FROM information_schema.tables 
   WHERE table_name = 'live_viewers'
);

-- 3. Vérifier les RLS policies sur live_streams
SELECT policyname, cmd, qual 
FROM pg_policies 
WHERE tablename = 'live_streams';

-- 4. IMPORTANT: Si pas de policy SELECT, créer une
DROP POLICY IF EXISTS "Anyone can view live streams" ON live_streams;
CREATE POLICY "Anyone can view live streams" ON live_streams
    FOR SELECT USING (true);

-- 5. S'assurer que RLS est activé
ALTER TABLE live_streams ENABLE ROW LEVEL SECURITY;

-- 6. Vérifier les policies sur live_viewers si la table existe
SELECT policyname, cmd, qual 
FROM pg_policies 
WHERE tablename = 'live_viewers';

SELECT 'Debug Lives terminé!' as result;
