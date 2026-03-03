-- ============================================
-- GUIDE: Créer les buckets Storage
-- ============================================
-- Les buckets Storage NE peuvent pas être créés avec du SQL
-- Il faut les créer via l'interface Supabase ou l'API REST
-- ============================================

-- ============================================
-- MÉTHODE 1: Via l'interface Supabase (RECOMMANDÉ)
-- ============================================

/*
1. Allez sur https://supabase.com/dashboard
2. Sélectionnez votre projet YIIKA
3. Cliquez sur "Storage" dans le menu gauche
4. Cliquez sur "Create bucket"

BUCKET 1: vendor-documents
- Nom: vendor-documents
- Public: NON (décochez "Make bucket public")
- Cliquez sur "Create bucket"

BUCKET 2: products
- Nom: products
- Public: OUI (cochez "Make bucket public")
- Cliquez sur "Create bucket"

BUCKET 3: ads (NOUVEAU - pour les bannières publicitaires)
- Nom: ads
- Public: OUI (cochez "Make bucket public")
- Cliquez sur "Create bucket"
*/

-- ============================================
-- MÉTHODE 2: Via l'API REST Supabase (optionnel)
-- ============================================

/*
Remplacez :
- <PROJECT-ID>: votre ID de projet Supabase
- <API-KEY>: votre clé d'API Supabase (anon ou service_role)

CRÉER LE BUCKET vendor-documents (PRIVÉ):
*/

-- Avec curl:
-- curl -X POST \
--   'https://<PROJECT-ID>.supabase.co/storage/v1/bucket' \
--   -H 'Authorization: Bearer <API-KEY>' \
--   -H 'Content-Type: application/json' \
--   -d '{
--     "name": "vendor-documents",
--     "public": false
--   }'

/*
CRÉER LE BUCKET products (PUBLIC):
*/

-- curl -X POST \
--   'https://<PROJECT-ID>.supabase.co/storage/v1/bucket' \
--   -H 'Authorization: Bearer <API-KEY>' \
--   -H 'Content-Type: application/json' \
--   -d '{
--     "name": "products",
--     "public": true
--   }'

-- ============================================
-- APRÈS CRÉATION: Configurer les règles d'accès
-- ============================================

/*
Pour chaque bucket, configurez les règles d'accès via l'interface:

1. Allez dans Storage > [nom du bucket] > Policies
2. Cliquez sur "New policy"

POUR vendor-documents (privé):
- Les vendeurs peuvent uploader leurs documents
- Les admins peuvent voir tous les documents

POUR products (public):
- N'importe qui peut voir les images
- Les vendeurs peuvent uploader
- Seul le vendeur peut supprimer ses images
*/

-- ============================================
-- VÉRIFIER LES BUCKETS CRÉÉS
-- ============================================

/*
Allez dans Storage > Buckets et vérifiez que vous voyez:
- vendor-documents (privé)
- products (public)
*/

-- ============================================
-- RÉSUMÉ DES CONFIGURATIONS
-- ============================================

/*
╔═══════════════════════════════════════════════════════════════╗
║                    BUCKETS STORAGE ALDI                       ║
╠═══════════════════╦════════════╦═══════╦═════════════════════╣
║ Nom               ║ Public     ║ Taille║ Fichiers autorisés  ║
╠═══════════════════╬════════════╬═══════╬═════════════════════╣
║ vendor-documents  ║ NON        ║ 10MB  ║ image/*, .pdf       ║
║ products          ║ OUI        ║ 5MB   ║ image/*             ║
║ ads               ║ OUI        ║ 2MB   ║ image/* (bannières) ║
╚═══════════════════╩════════════╩═══════╩═════════════════════╝
*/
