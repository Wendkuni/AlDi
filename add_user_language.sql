-- ============================================
-- Ajout de la colonne langue dans la table users
-- Pour persister la préférence de langue par compte
-- ============================================

-- 1. Ajouter la colonne language à la table users
ALTER TABLE users ADD COLUMN IF NOT EXISTS language VARCHAR(5) DEFAULT 'fr';

-- 2. Créer un index pour les requêtes
CREATE INDEX IF NOT EXISTS idx_users_language ON users(language);

-- 3. Mettre à jour les utilisateurs existants avec la langue par défaut
UPDATE users SET language = 'fr' WHERE language IS NULL;

-- 4. Ajouter un commentaire sur la colonne
COMMENT ON COLUMN users.language IS 'Code de langue préféré de l''utilisateur (fr, en, zh)';

-- ============================================
-- Vérification
-- ============================================
SELECT 
    'Colonne language ajoutée avec succès!' as status,
    COUNT(*) as total_users,
    COUNT(CASE WHEN language = 'fr' THEN 1 END) as french_users,
    COUNT(CASE WHEN language = 'en' THEN 1 END) as english_users,
    COUNT(CASE WHEN language = 'zh' THEN 1 END) as chinese_users
FROM users;
