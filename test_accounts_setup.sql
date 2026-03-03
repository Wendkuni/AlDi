-- ============================================
-- GUIDE: Configuration et Test des Comptes
-- ============================================

-- ============================================
-- ÉTAPE 1: Configurer les clés Supabase dans Flutter
-- ============================================

/*
🔑 URGENT: Vous devez d'abord configurer vos clés Supabase

1. Allez sur https://supabase.com/dashboard → votre projet YIIKA
2. Settings → API
3. Copiez:
   - Project URL (ex: https://xxxxx.supabase.co)
   - anon/public key (commence par eyJ...)

4. Ouvrez le fichier: lib/core/constants/app_constants.dart
5. Remplacez:
   static const String supabaseUrl = 'YOUR_SUPABASE_URL';
   static const String supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';

   Par vos vraies valeurs:
   static const String supabaseUrl = 'https://xxxxx.supabase.co';
   static const String supabaseAnonKey = 'eyJ...votre_clé...';
*/

-- ============================================
-- ÉTAPE 2: Créer des comptes de test
-- ============================================

-- 2.1 Créer un compte CLIENT de test
-- Dans Supabase Dashboard > Authentication > Users > Add user

/*
CLIENT TEST:
- Email: client@test.com
- Password: Test123!
- Confirm password: Test123!
- Cliquez sur "Create user"

Ensuite, exécutez cette requête SQL pour créer l'utilisateur dans la table users:
*/

INSERT INTO users (
  id,
  email,
  full_name,
  user_type,
  phone,
  is_active
) VALUES (
  (SELECT id FROM auth.users WHERE email = 'client@test.com'),
  'client@test.com',
  'Client Test',
  'customer',
  '+226 70 00 00 00',
  true
) ON CONFLICT (email) DO NOTHING;

-- 2.2 Créer un compte VENDEUR de test

/*
VENDEUR TEST:
- Dans Supabase Dashboard > Authentication > Users > Add user
- Email: vendeur@test.com
- Password: Test123!
- Cliquez sur "Create user"

Ensuite, exécutez ces requêtes SQL:
*/

-- Créer l'utilisateur vendeur
INSERT INTO users (
  id,
  email,
  full_name,
  user_type,
  phone,
  is_active
) VALUES (
  (SELECT id FROM auth.users WHERE email = 'vendeur@test.com'),
  'vendeur@test.com',
  'Vendeur Test',
  'vendor',
  '+226 70 00 00 01',
  true
) ON CONFLICT (email) DO NOTHING;

-- Créer le profil vendeur (pour accéder au dashboard vendeur)
INSERT INTO vendors (
  user_id,
  shop_name,
  description,
  phone,
  address,
  siret,
  id_document_url,
  business_document_url,
  is_approved
) VALUES (
  (SELECT id FROM auth.users WHERE email = 'vendeur@test.com'),
  'Boutique Test',
  'Boutique de démonstration',
  '+226 70 00 00 01',
  'Ouagadougou, Burkina Faso',
  'SIRET-TEST-123',
  'https://via.placeholder.com/150',
  'https://via.placeholder.com/150',
  true  -- Approuvé directement pour les tests
) ON CONFLICT (user_id) DO NOTHING;

-- 2.3 Compte ADMIN (déjà créé)

/*
ADMIN (déjà créé):
- Email: antoinekonate@gmail.com
- Password: [votre mot de passe]
- Rôle: super_admin
*/

-- ============================================
-- ÉTAPE 3: Tester les connexions
-- ============================================

/*
DANS L'APPLICATION FLUTTER:

1. TESTER LE COMPTE CLIENT:
   - Ouvrir l'app
   - Cliquer sur "Se connecter"
   - Email: client@test.com
   - Password: Test123!
   - ✅ Devrait rediriger vers /home (écran d'accueil client)

2. TESTER LE COMPTE VENDEUR:
   - Se déconnecter
   - Se connecter avec:
     Email: vendeur@test.com
     Password: Test123!
   - ✅ Devrait avoir accès au dashboard vendeur (/vendor/dashboard)

3. TESTER LE COMPTE ADMIN:
   - Aller sur /admin/login (route spéciale admin)
   - Email: antoinekonate@gmail.com
   - Password: [votre mot de passe]
   - ✅ Devrait rediriger vers /admin/dashboard
*/

-- ============================================
-- ÉTAPE 4: Vérifier les comptes créés
-- ============================================

-- Vérifier tous les utilisateurs dans auth.users
SELECT id, email, created_at, email_confirmed_at
FROM auth.users
ORDER BY created_at DESC;

-- Vérifier les utilisateurs dans la table users
SELECT id, email, full_name, user_type, is_active
FROM users
ORDER BY created_at DESC;

-- Vérifier les admins
SELECT id, email, full_name, role, is_active
FROM admins
WHERE is_active = true;

-- Vérifier les vendeurs
SELECT v.id, v.shop_name, v.is_approved, u.email
FROM vendors v
JOIN users u ON v.user_id = u.id;

-- ============================================
-- ÉTAPE 5: Résolution des problèmes courants
-- ============================================

/*
PROBLÈME: "Supabase not initialized"
SOLUTION: Vérifier que les clés dans app_constants.dart sont correctes

PROBLÈME: "Invalid credentials"
SOLUTION: 
1. Vérifier le mot de passe dans Supabase Dashboard
2. Ou réinitialiser le mot de passe via Email

PROBLÈME: "User not found in users table"
SOLUTION: Exécuter les INSERT INTO users ci-dessus

PROBLÈME: Le vendeur ne voit pas son dashboard
SOLUTION: Vérifier que le profil vendors est créé et approuvé (is_approved = true)

PROBLÈME: L'admin ne peut pas se connecter
SOLUTION: Vérifier que l'email existe dans la table admins avec role = 'super_admin'
*/

-- ============================================
-- RÉSUMÉ DES COMPTES DE TEST
-- ============================================

/*
╔════════════════════════════════════════════════════════════════╗
║                  COMPTES DE TEST YIIKA                         ║
╠═════════════════╦══════════════════════╦═══════════════════════╣
║ Type            ║ Email                ║ Accès                 ║
╠═════════════════╬══════════════════════╬═══════════════════════╣
║ 👤 Client       ║ client@test.com      ║ /home                 ║
║ 🏪 Vendeur      ║ vendeur@test.com     ║ /vendor/dashboard     ║
║ 👑 Super Admin  ║ antoinekonate@...    ║ /admin/dashboard      ║
╚═════════════════╩══════════════════════╩═══════════════════════╝

📌 Mot de passe pour tous les comptes de test: Test123!
📌 (Sauf votre admin qui utilise le mot de passe que vous avez défini)
*/
