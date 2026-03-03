-- =====================================================
-- MISE À JOUR POUR LES MESSAGES VOCAUX
-- Exécutez ce script dans Supabase SQL Editor
-- =====================================================

-- Ajouter les colonnes pour les messages vocaux dans la table messages
ALTER TABLE messages 
ADD COLUMN IF NOT EXISTS message_type TEXT DEFAULT 'text',
ADD COLUMN IF NOT EXISTS audio_url TEXT,
ADD COLUMN IF NOT EXISTS audio_duration INTEGER;

-- Créer un index sur le type de message
CREATE INDEX IF NOT EXISTS idx_messages_type ON messages(message_type);

-- =====================================================
-- CRÉER LE BUCKET DE STOCKAGE POUR LES MESSAGES
-- =====================================================

-- Créer le bucket 'messages' pour stocker les fichiers audio
INSERT INTO storage.buckets (id, name, public)
VALUES ('messages', 'messages', true)
ON CONFLICT (id) DO NOTHING;

-- =====================================================
-- POLITIQUES RLS POUR LE BUCKET MESSAGES
-- =====================================================

-- Politique pour permettre l'upload de fichiers audio
CREATE POLICY "Allow authenticated users to upload voice messages"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (bucket_id = 'messages');

-- Politique pour permettre la lecture des fichiers audio
CREATE POLICY "Allow public to read voice messages"
ON storage.objects FOR SELECT
TO public
USING (bucket_id = 'messages');

-- Politique pour permettre la suppression par le propriétaire
CREATE POLICY "Allow users to delete their own voice messages"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'messages' 
  AND (storage.foldername(name))[1] = 'voice_messages'
  AND (storage.foldername(name))[2] = auth.uid()::text
);

-- =====================================================
-- VÉRIFICATION
-- =====================================================
-- Vérifier que les colonnes ont été ajoutées
SELECT column_name, data_type, column_default 
FROM information_schema.columns 
WHERE table_name = 'messages' 
AND column_name IN ('message_type', 'audio_url', 'audio_duration');
