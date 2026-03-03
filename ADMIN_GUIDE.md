# Panneau d'Administration YIIKA

## 📋 Vue d'ensemble

Le panneau d'administration YIIKA est une interface web complète permettant aux administrateurs de gérer l'ensemble de la plateforme. Il inclut un système complet de traçabilité et de gestion multi-administrateurs.

---

## 🔐 Hiérarchie des Rôles

### Super Admin
- **Permissions complètes** sur toute la plateforme
- Peut créer, modifier et supprimer d'autres administrateurs
- Accès à toutes les fonctionnalités
- Visualisation de toutes les activités

### Admin
- Gestion des utilisateurs et vendeurs
- Gestion des produits et commandes
- Accès aux rapports et statistiques
- **NE PEUT PAS** créer d'autres administrateurs

### Modérateur
- Visualisation des données
- Modération des produits
- Accès limité aux modifications
- **NE PEUT PAS** gérer les utilisateurs ou admins

---

## 🚀 Configuration Initiale

### 1. Exécuter le SQL d'administration

Dans votre console Supabase SQL, exécutez le fichier `admin_setup.sql`:

```sql
-- Le fichier créera automatiquement:
-- - Table admins
-- - Table admin_logs
-- - Table admin_sessions
-- - Table dashboard_stats
-- - Toutes les politiques RLS
-- - Vues et fonctions utiles
```

### 2. Créer le premier Super Admin

**Important**: Avant de créer l'entrée dans la table `admins`, vous devez d'abord créer l'utilisateur dans Supabase Auth.

#### Étape 2.1: Créer l'utilisateur dans Supabase Auth

1. Allez dans votre projet Supabase
2. Menu **Authentication** > **Users**
3. Cliquez sur **Add user** > **Create new user**
4. Entrez:
   - Email: `admin@yiika.bf`
   - Password: `VotreMotDePasseSecurise123!`
   - Auto Confirm User: ✅ (coché)
5. Cliquez sur **Create user**
6. **COPIEZ L'UUID** de l'utilisateur créé

#### Étape 2.2: Créer l'entrée admin

Dans l'éditeur SQL, remplacez `REMPLACER_PAR_VOTRE_UUID_SUPABASE_AUTH` par l'UUID copié:

```sql
INSERT INTO admins (
  id,
  email,
  full_name,
  role,
  is_active
) VALUES (
  'COLLEZ_ICI_VOTRE_UUID',  -- UUID de Supabase Auth
  'admin@yiika.bf',
  'Super Admin',
  'super_admin',
  TRUE
);
```

### 3. Configurer les routes

Ajoutez les routes admin dans `lib/core/utils/router.dart`:

```dart
GoRoute(
  path: '/admin/login',
  name: 'admin-login',
  builder: (context, state) => const AdminLoginPage(),
),
GoRoute(
  path: '/admin/dashboard',
  name: 'admin-dashboard',
  builder: (context, state) => const AdminDashboardPage(),
),
GoRoute(
  path: '/admin/admins',
  name: 'admin-management',
  builder: (context, state) => const AdminManagementPage(),
),
GoRoute(
  path: '/admin/logs',
  name: 'admin-logs',
  builder: (context, state) => const AdminActivityLogsPage(),
),
```

---

## 📱 Pages du Dashboard

### 1. Page de Connexion (`AdminLoginPage`)

**URL**: `/admin/login`

**Fonctionnalités**:
- Authentification sécurisée via Supabase Auth
- Vérification du statut admin
- Création automatique d'une session
- Enregistrement dans les logs

**Sécurité**:
- Toutes les tentatives de connexion sont enregistrées
- L'IP et le User-Agent sont capturés
- Les admins inactifs ne peuvent pas se connecter

### 2. Dashboard Principal (`AdminDashboardPage`)

**URL**: `/admin/dashboard`

**Vue d'ensemble**:
- **Statistiques en temps réel**:
  - Nombre total d'utilisateurs
  - Nombre de produits actifs
  - Nombre de commandes
  - Admins actuellement connectés

- **Administrateurs connectés**:
  - Nom et email
  - Durée de la session
  - Indicateur visuel (en ligne)
  - Mise en évidence de l'utilisateur actuel

- **Activité récente**:
  - 10 dernières actions
  - Icônes colorées par type d'action
  - Horodatage relatif

**Menu de navigation**:
- Tableau de bord
- Utilisateurs
- Produits
- Commandes
- Paiements
- Administrateurs (Super Admin uniquement)
- Historique d'actions
- Admins connectés
- Statistiques
- Paramètres

### 3. Gestion des Administrateurs (`AdminManagementPage`)

**URL**: `/admin/admins`

**Permissions requises**: Super Admin uniquement

**Fonctionnalités**:

#### Créer un administrateur
1. Cliquez sur l'icône **+** dans l'AppBar
2. Remplissez le formulaire:
   - Email
   - Nom complet
   - Mot de passe (min 8 caractères)
   - Rôle (Super Admin / Admin / Modérateur)
3. L'action est enregistrée dans les logs

#### Visualiser les administrateurs
- Liste complète avec:
  - Avatar coloré par rôle
  - Statut (Actif/Inactif)
  - Dernière connexion
  - Badge "VOUS" pour l'admin actuel

#### Actions disponibles
- **Activer/Désactiver**: Bascule le statut d'un admin
- **Supprimer**: Supprime définitivement un admin
- ⚠️ **On ne peut pas se supprimer soi-même**

### 4. Historique d'Activité (`AdminActivityLogsPage`)

**URL**: `/admin/logs`

**Fonctionnalités**:

#### Filtres disponibles
- **Par catégorie**: Auth, Admins, Users, Products, Orders, Payments, Reports, Settings
- **Par période**: Sélection d'une plage de dates
- **Effacer les filtres**: Bouton pour réinitialiser

#### Affichage des logs
- **Vue condensée**:
  - Icône colorée par type d'action
  - Action effectuée
  - Catégorie
  - Date et heure
  - Description

- **Vue détaillée** (cliquer pour développer):
  - Admin ID
  - Type de cible
  - ID de la cible
  - Adresse IP
  - User Agent
  - **Détails des changements** (JSON formaté)

#### Code couleur des actions
- 🟢 **Vert**: Connexion / login
- 🔵 **Bleu**: Création
- 🟠 **Orange**: Modification
- 🔴 **Rouge**: Suppression
- ⚫ **Gris**: Déconnexion
- 🟣 **Violet**: Autres actions

---

## 🔍 Système de Traçabilité

### Qu'est-ce qui est enregistré?

**Automatiquement enregistré pour chaque action**:
- ✅ ID de l'administrateur
- ✅ Type d'action (create, update, delete, etc.)
- ✅ Catégorie (users, products, orders, etc.)
- ✅ Cible de l'action (type et ID)
- ✅ Détails des modifications (avant/après)
- ✅ Adresse IP
- ✅ User Agent
- ✅ Date et heure précise
- ✅ Description textuelle

### Sessions administrateurs

**Chaque connexion crée une session** qui enregistre:
- Admin qui s'est connecté (nom et email)
- Heure de connexion
- Heure de déconnexion
- Durée totale de la session
- IP et User Agent
- Statut (actif/terminé)

### Qui peut voir les logs?

- **Super Admin**: Tous les logs
- **Admin**: Tous les logs (lecture seule)
- **Modérateur**: Logs de leur propre activité uniquement

---

## 📊 Utilisation du Service de Logs

### Dans votre code

```dart
import 'package:yiika_app/core/services/admin_log_service.dart';

// Enregistrer une création
await AdminLogService.logCreate(
  adminId: currentAdminId,
  targetType: 'product',
  targetId: newProductId,
  category: AdminLogService.categoryProducts,
  data: {
    'name': 'Nouveau produit',
    'price': 5000,
  },
);

// Enregistrer une modification
await AdminLogService.logUpdate(
  adminId: currentAdminId,
  targetType: 'user',
  targetId: userId,
  category: AdminLogService.categoryUsers,
  oldData: {'status': 'active'},
  newData: {'status': 'banned'},
);

// Enregistrer une suppression
await AdminLogService.logDelete(
  adminId: currentAdminId,
  targetType: 'product',
  targetId: productId,
  category: AdminLogService.categoryProducts,
  data: productData,
);

// Action personnalisée
await AdminLogService.logAction(
  adminId: currentAdminId,
  action: 'export_report',
  category: AdminLogService.categoryReports,
  description: 'Export des ventes du mois',
);
```

---

## 🔒 Sécurité

### Row Level Security (RLS)

Toutes les tables admin sont protégées par RLS:

```sql
-- Seuls les admins actifs peuvent lire les données
CREATE POLICY "Admins can view" ON admins
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM admins 
      WHERE id = auth.uid() AND is_active = TRUE
    )
  );

-- Seuls les super admins peuvent créer des admins
CREATE POLICY "Super admins can create" ON admins
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM admins 
      WHERE id = auth.uid() AND role = 'super_admin'
    )
  );
```

### Bonnes pratiques

1. **Mots de passe forts**: Minimum 8 caractères, avec majuscules, minuscules et chiffres
2. **Audits réguliers**: Vérifiez les logs d'activité régulièrement
3. **Rotation des admins**: Désactivez les comptes inutilisés
4. **Principe du moindre privilège**: Donnez le rôle minimum nécessaire
5. **Sessions limitées**: Déconnectez-vous après utilisation

---

## 📈 Statistiques et Rapports

### Vue d'ensemble du Dashboard

```sql
-- Vue créée automatiquement
SELECT * FROM admin_dashboard_overview;
```

Retourne:
- Total utilisateurs
- Total vendeurs
- Total produits
- Total commandes
- Revenu total
- Commandes en attente
- Commandes livrées
- Commandes annulées
- Nouveaux utilisateurs aujourd'hui
- Nouvelles commandes aujourd'hui
- Admins actuellement connectés

### Statistiques d'un admin

```sql
SELECT * FROM get_admin_stats('admin-uuid-ici');
```

Retourne:
- Total d'actions effectuées
- Actions aujourd'hui
- Dernière connexion
- Nombre de sessions

### Activité récente

```sql
SELECT * FROM admin_recent_activity;
```

Retourne les 100 dernières actions avec le nom et l'email de l'admin.

---

## 🛠️ Maintenance

### Nettoyer les anciennes sessions

```sql
-- Marquer comme inactives les sessions de plus de 24h
UPDATE admin_sessions 
SET is_active = FALSE, logout_at = login_at + INTERVAL '24 hours'
WHERE is_active = TRUE 
  AND login_at < NOW() - INTERVAL '24 hours';
```

### Archiver les vieux logs

```sql
-- Créer une table d'archive
CREATE TABLE admin_logs_archive AS 
SELECT * FROM admin_logs 
WHERE created_at < NOW() - INTERVAL '6 months';

-- Supprimer les logs archivés
DELETE FROM admin_logs 
WHERE created_at < NOW() - INTERVAL '6 months';
```

### Calculer les statistiques quotidiennes

```sql
-- À exécuter chaque jour (créer un cron job)
SELECT calculate_daily_stats();
```

---

## ⚠️ Dépannage

### Impossible de se connecter

1. Vérifiez que l'utilisateur existe dans Supabase Auth
2. Vérifiez que l'entrée existe dans la table `admins`
3. Vérifiez que `is_active = TRUE`
4. Vérifiez les logs d'erreur Supabase

### Les logs ne s'enregistrent pas

1. Vérifiez les politiques RLS sur `admin_logs`
2. Vérifiez que l'admin est authentifié
3. Consultez les erreurs dans la console

### Un admin ne peut pas créer d'autres admins

1. Vérifiez que son rôle est `super_admin`
2. Vérifiez les politiques RLS
3. Vérifiez que `is_active = TRUE`

---

## 📞 Support

Pour toute question sur le système d'administration:
- Documentation technique: `/docs`
- Email: admin-support@yiika.bf

---

## 🔄 Changelog

### Version 1.0.0 (Janvier 2026)
- ✅ Système complet d'administration
- ✅ Gestion multi-administrateurs
- ✅ Traçabilité complète des actions
- ✅ Sessions avec suivi en temps réel
- ✅ Dashboard avec statistiques
- ✅ Filtrage avancé des logs
- ✅ Sécurité RLS complète
- ✅ Vues et fonctions SQL optimisées

---

<div align="center">
  <p><strong>YIIKA Admin Dashboard</strong></p>
  <p>Système de gestion complet avec traçabilité totale</p>
</div>
