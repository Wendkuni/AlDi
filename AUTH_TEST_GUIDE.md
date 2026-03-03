# 🔐 Guide de Test - Authentification YIIKA

## ✅ Problèmes Corrigés

### 1. Politiques RLS Manquantes (Critique)
- **Problème**: Pas de politique `INSERT` sur la table `users`
- **Solution**: Ajout du fichier `fix_auth_rls.sql` avec les politiques nécessaires

### 2. Trigger Automatique pour Profil Utilisateur
- **Problème**: Le code essayait de créer manuellement le profil après l'inscription
- **Solution**: Trigger `on_auth_user_created` qui crée automatiquement le profil

### 3. Code Flutter Corrigé
- `register_page.dart`: Utilise maintenant les metadata de Supabase Auth
- `login_page.dart`: Meilleure gestion des erreurs
- `splash_screen.dart`: Vérifie maintenant si l'utilisateur est connecté

### 4. Colonne `is_banned` Manquante
- Ajoutée dans le script SQL et le modèle UserModel

---

## 🚀 Instructions de Configuration

### Étape 1: Exécuter le Script SQL
1. Allez sur **Supabase Dashboard** → **SQL Editor**
2. Copiez et collez le contenu de `fix_auth_rls.sql`
3. Cliquez sur **Run**
4. Vérifiez que toutes les requêtes s'exécutent sans erreur

### Étape 2: Désactiver la Confirmation Email (Pour les Tests)
1. Allez sur **Supabase Dashboard** → **Authentication** → **Providers** → **Email**
2. Décochez **"Confirm email"**
3. Sauvegardez

### Étape 3: Vérifier les Clés Supabase
Dans `lib/core/constants/app_constants.dart`:
```dart
static const String supabaseUrl = 'https://oetinkyyuvjorhkzczhr.supabase.co';
static const String supabaseAnonKey = 'eyJ...'; // Votre clé
```

---

## 🧪 Tests à Effectuer

### Test 1: Inscription
1. Lancez l'app: `flutter run`
2. Allez sur la page d'inscription
3. Remplissez:
   - Nom: `Test User`
   - Email: `test@example.com`
   - Téléphone: `+226 70 00 00 00`
   - Mot de passe: `Test123!`
4. ✅ **Attendu**: Compte créé, redirection vers `/home`

### Test 2: Connexion
1. Déconnectez-vous si connecté
2. Allez sur la page de connexion
3. Entrez: `test@example.com` / `Test123!`
4. ✅ **Attendu**: Connexion réussie, redirection vers `/home`

### Test 3: Vérification en Base
Exécutez dans Supabase SQL Editor:
```sql
-- Vérifier que l'utilisateur existe dans auth.users
SELECT id, email FROM auth.users WHERE email = 'test@example.com';

-- Vérifier que le profil existe dans public.users
SELECT * FROM public.users WHERE email = 'test@example.com';
```

### Test 4: Persistance de Session
1. Connectez-vous
2. Fermez l'app
3. Rouvrez l'app
4. ✅ **Attendu**: Redirection directe vers `/home` (pas de login)

---

## ⚠️ Messages d'Erreur Courants

| Erreur | Cause | Solution |
|--------|-------|----------|
| `new row violates row-level security policy` | Politique INSERT manquante | Exécuter `fix_auth_rls.sql` |
| `Email not confirmed` | Confirmation email activée | Désactiver dans Supabase |
| `Invalid login credentials` | Email/mot de passe incorrect | Vérifier les identifiants |
| `User already registered` | Email déjà utilisé | Utiliser un autre email |

---

## 📁 Fichiers Modifiés

1. **`fix_auth_rls.sql`** (nouveau) - Script SQL de correction RLS
2. **`lib/features/auth/presentation/pages/register_page.dart`** - Utilise metadata Auth
3. **`lib/features/auth/presentation/pages/login_page.dart`** - Meilleure gestion erreurs
4. **`lib/features/auth/presentation/pages/splash_screen.dart`** - Vérification session
5. **`lib/features/auth/domain/user_model.dart`** - Ajout `isBanned` et `profileImageUrl`
6. **Fichiers admin** - Correction des chemins d'import

---

## 🔒 Vérification des Politiques RLS

Après exécution du script, vérifiez avec:
```sql
SELECT policyname, cmd, qual, with_check 
FROM pg_policies 
WHERE tablename = 'users';
```

Vous devriez voir:
- `Users can insert their own profile` (INSERT)
- `Users can view their own profile` (SELECT)
- `Users can update their own profile` (UPDATE)
- `Authenticated users can view all users` (SELECT)
