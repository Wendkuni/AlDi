# 🎮 Fonctionnalités de Gamification YIIKA

Cette documentation décrit les nouvelles fonctionnalités de gamification inspirées de Pinduoduo, implémentées pour augmenter l'engagement utilisateur et les ventes.

## 📋 Table des matières

1. [Ventes Flash](#ventes-flash)
2. [Achat Groupé](#achat-groupé)
3. [Check-in Quotidien](#check-in-quotidien)
4. [Système de Parrainage](#système-de-parrainage)
5. [Configuration Supabase](#configuration-supabase)
6. [Routes de Navigation](#routes-de-navigation)

---

## ⚡ Ventes Flash

### Description
Des ventes à durée limitée avec des réductions importantes pour créer un sentiment d'urgence.

### Caractéristiques
- **Countdown Timer** : Affichage du temps restant en temps réel
- **Stock limité** : Barre de progression du stock vendu
- **Notifications** : Alertes avant le début et la fin
- **Catégories** : Actives / À venir

### Fichiers concernés
```
lib/features/gamification/
├── domain/flash_sale_model.dart
├── data/flash_sale_service.dart
├── presentation/
│   ├── pages/flash_sales_page.dart
│   └── widgets/flash_sale_card.dart
```

### Utilisation
```dart
// Navigation
context.push('/flash-sales');

// Service
final sales = await FlashSaleService.getActiveFlashSales();
await FlashSaleService.purchaseFlashSale(saleId, quantity);
```

---

## 👥 Achat Groupé

### Description
Permet aux utilisateurs de former des groupes pour obtenir des prix réduits.

### Caractéristiques
- **Paliers de prix** : Plus le groupe est grand, plus le prix baisse
- **Code de partage** : Unique pour chaque groupe
- **Partage WhatsApp** : Inviter des amis facilement
- **Timer** : Temps limite pour former le groupe

### Paliers de prix typiques
| Participants | Réduction |
|-------------|-----------|
| 1-4         | Prix normal |
| 5-9         | -10%      |
| 10-19       | -20%      |
| 20+         | -30%      |

### Fichiers concernés
```
lib/features/gamification/
├── domain/group_purchase_model.dart
├── data/group_purchase_service.dart
└── presentation/pages/group_purchases_page.dart
```

### Utilisation
```dart
// Navigation
context.push('/group-purchases');

// Service
await GroupPurchaseService.createGroup(productId);
await GroupPurchaseService.joinGroupByCode('ABC123');
```

---

## 📅 Check-in Quotidien

### Description
Système de fidélité où les utilisateurs gagnent des points en se connectant chaque jour.

### Caractéristiques
- **Points quotidiens** : 10 pts par check-in
- **Bonus de série** :
  - 3 jours consécutifs : +15 pts
  - 7 jours consécutifs : +30 pts
  - 14 jours consécutifs : +50 pts
  - 30 jours consécutifs : +100 pts
- **Calendrier** : Visualisation des 7 derniers jours
- **Niveaux de fidélité** : Bronze → Argent → Or → Platine → Diamant

### Niveaux de fidélité
| Niveau   | Points requis | Avantages |
|----------|--------------|-----------|
| Bronze   | 0            | Base      |
| Argent   | 500          | +5% pts   |
| Or       | 2000         | +10% pts  |
| Platine  | 5000         | +15% pts  |
| Diamant  | 10000        | +20% pts  |

### Fichiers concernés
```
lib/features/gamification/
├── domain/user_points_model.dart
├── data/gamification_service.dart
└── presentation/pages/daily_checkin_page.dart
```

### Utilisation
```dart
// Navigation
context.push('/checkin');

// Service
await GamificationService.performDailyCheckin();
final points = await GamificationService.getUserPoints();
```

---

## 🎁 Système de Parrainage

### Description
Programme de parrainage avec codes et récompenses pour le parrain et le filleul.

### Caractéristiques
- **Code unique** : Format YIIKA-XXXXXX
- **Partage multi-canal** : WhatsApp, SMS, Copier
- **Récompenses** :
  - Parrain : 500 pts au premier achat du filleul
  - Filleul : 200 pts à l'inscription
- **Suivi** : Liste des filleuls et leur statut

### Statuts de parrainage
| Statut    | Description                    |
|-----------|-------------------------------|
| En attente| Filleul inscrit, pas d'achat  |
| Complété  | Premier achat effectué        |
| Récompensé| Points attribués              |
| Expiré    | Délai dépassé (30 jours)      |

### Fichiers concernés
```
lib/features/gamification/
├── domain/referral_model.dart
├── data/referral_service.dart
└── presentation/pages/referral_page.dart
```

### Utilisation
```dart
// Navigation
context.push('/referral');

// Service
final code = await ReferralService.getMyReferralCode();
await ReferralService.applyReferralCode('ABC123');
```

---

## 🗄️ Configuration Supabase

### Exécuter le script SQL
1. Connectez-vous à votre projet Supabase
2. Allez dans **SQL Editor**
3. Copiez et exécutez le contenu de `gamification_setup.sql`

### Tables créées
- `flash_sales` - Ventes flash
- `flash_sale_purchases` - Achats de ventes flash
- `group_purchases` - Achats groupés
- `group_purchase_participants` - Participants aux groupes
- `user_points` - Points utilisateurs
- `points_history` - Historique des transactions
- `daily_checkins` - Check-ins quotidiens
- `referral_codes` - Codes de parrainage
- `referrals` - Relations parrain/filleul
- `coupons` - Coupons de réduction
- `user_coupons` - Coupons des utilisateurs

### Fonctions PostgreSQL
- `perform_daily_checkin()` - Effectuer le check-in
- `apply_referral_code()` - Appliquer un code parrain
- `generate_share_code()` - Générer des codes uniques

---

## 🧭 Routes de Navigation

| Route            | Page                | Description              |
|-----------------|---------------------|--------------------------|
| `/flash-sales`  | FlashSalesPage      | Liste des ventes flash   |
| `/group-purchases` | GroupPurchasesPage | Achats groupés         |
| `/checkin`      | DailyCheckinPage    | Check-in et points       |
| `/referral`     | ReferralPage        | Parrainage               |

### Accès depuis la page d'accueil
Les 4 fonctionnalités sont accessibles via des boutons d'accès rapide sur la page d'accueil (`/home`).

---

## 📦 Dépendances ajoutées

```yaml
dependencies:
  share_plus: ^10.0.0    # Partage vers WhatsApp, SMS, etc.
  url_launcher: ^6.3.0   # Ouvrir WhatsApp et autres apps
```

---

## 🚀 Prochaines étapes suggérées

1. **Notifications Push** : Alertes pour les ventes flash et les groupes
2. **Gamification Admin** : Interface pour créer/gérer les ventes flash
3. **Analytics** : Tracking des performances des fonctionnalités
4. **Coupons automatiques** : Distribution de coupons aux niveaux fidélité
5. **Roue de la fortune** : Mini-jeu pour gagner des points

---

## 📝 Notes pour les développeurs

- Tous les services utilisent `SupabaseService.client` pour la connexion
- Les erreurs sont gérées avec des `try-catch` et des messages utilisateur
- Les abonnements temps réel sont disponibles pour les ventes flash et achats groupés
- Les points sont centralisés dans la table `user_points` avec historique complet
