# 📱 Optimisations Performance - YiiKA

Ce document décrit les optimisations mises en place pour rendre l'application légère et performante, même avec une connexion internet médiocre (typique au Burkina Faso).

## 🎯 Objectifs

- **App légère** : Chargement rapide, peu de données téléchargées
- **Fonctionne offline** : Mode hors-ligne avec synchronisation différée
- **Connexion adaptative** : Comportement adapté à la qualité du réseau
- **Cache intelligent** : Données locales pour accès instantané

---

## 📦 Services Créés

### 1. `ConnectivityService` (`lib/core/services/connectivity_service.dart`)

Surveille la qualité de connexion en temps réel.

```dart
// Qualités détectées
enum ConnectionQuality {
  none,     // Hors ligne
  poor,     // < 3G, latence > 500ms
  moderate, // 3G, latence 200-500ms
  good,     // 4G/WiFi, latence < 200ms
}

// Utilisation
final quality = ConnectivityService().currentQuality;
ConnectivityService().qualityStream.listen((quality) {
  // Réagir aux changements
});

// Paramètres adaptatifs
quality.pageSize;     // 5-20 éléments
quality.imageQuality; // 30-80%
quality.maxImageSize; // 150-600px
quality.timeout;      // 10-30 secondes
```

### 2. `SyncService` (`lib/core/services/sync_service.dart`)

Gère les actions hors-ligne avec synchronisation automatique.

```dart
// Actions supportées
SyncActionType.addToCart
SyncActionType.removeFromCart
SyncActionType.updateCartQuantity
SyncActionType.addFavorite
SyncActionType.removeFavorite
SyncActionType.submitReview

// Utilisation
await SyncService().addAction(
  SyncActionType.addToCart,
  {'product_id': 'xxx', 'quantity': 2},
);

// Synchronisation automatique quand connexion retrouvée
// ou manuelle:
await SyncService().syncNow();
```

### 3. `OptimizedSupabaseService` (`lib/core/services/optimized_supabase_service.dart`)

Requêtes Supabase avec cache et timeouts adaptatifs.

```dart
// Cache-first strategy (Stale-While-Revalidate)
final products = await OptimizedSupabaseService().fetchWithCacheFirst(
  table: 'products',
  cacheKey: 'featured_products',
  select: 'id, name, price, image_urls',
  orderBy: 'view_count',
  ascending: false,
  limit: 10,
  cacheDuration: const Duration(minutes: 5),
);

// Fetch avec retry automatique
final data = await OptimizedSupabaseService().executeWithRetry(
  request: () => supabase.from('table').select(),
  maxRetries: 3,
  fallbackValue: [],
);

// Préchargement en arrière-plan
await OptimizedSupabaseService().preload(
  table: 'categories',
  cacheKey: 'all_categories',
  cacheDuration: const Duration(hours: 1),
);
```

---

## 🖼️ Widgets Optimisés

### `OptimizedProductCard` (`lib/features/shared/presentation/widgets/optimized_product_card.dart`)

Carte produit avec image adaptative selon la connexion.

```dart
OptimizedProductCard(
  product: productData,
  showRating: true,
  showDiscount: true,
  onTap: () => navigateToProduct(),
)
```

### `PaginatedProductList` (`lib/features/shared/presentation/widgets/paginated_product_list.dart`)

Liste paginée avec lazy loading et cache.

```dart
PaginatedProductList(
  categoryId: 'cat_123',
  filter: 'featured', // 'featured', 'new', 'popular'
  showFilters: true,
)
```

### `ProductsGridSkeleton`

Skeleton loader pendant le chargement.

```dart
ProductsGridSkeleton(itemCount: 6)
```

---

## 🌐 Indicateur de Connexion

Un banner s'affiche automatiquement en haut de l'app selon la qualité:

| État | Couleur | Message |
|------|---------|---------|
| 🔴 Hors ligne | Rouge | "Hors ligne - Mode limité actif" |
| 🟠 Faible | Orange | "Connexion faible" |
| 🟡 Moyenne | Ambre | "Connexion moyenne" |
| 🟢 Bonne | - | Pas de banner |

Affiche aussi le nombre d'actions en attente de synchronisation.

---

## ⚡ Stratégies d'Optimisation

### 1. **Cache-First (Stale-While-Revalidate)**
1. Afficher le cache immédiatement
2. Rafraîchir en arrière-plan
3. Mettre à jour l'UI quand nouvelles données arrivent

### 2. **Pagination Adaptative**
- Connexion faible: 5 items/page
- Connexion moyenne: 10 items/page
- Bonne connexion: 20 items/page

### 3. **Images Optimisées**
```
# URL transformée selon connexion
Original: https://supabase.../image.jpg
Faible:   https://supabase.../image.jpg?width=150&quality=30
Moyenne:  https://supabase.../image.jpg?width=300&quality=50
Bonne:    https://supabase.../image.jpg?width=600&quality=80
```

### 4. **Timeouts Adaptatifs**
- Connexion faible: 30 secondes
- Connexion moyenne: 15 secondes
- Bonne connexion: 10 secondes

### 5. **Actions Offline**
- Ajout/Suppression panier sauvegardés localement
- Favoris sauvegardés localement
- Synchronisation automatique quand connexion retrouvée

---

## 🔧 Configuration dans `main.dart`

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // 1. Cache local (Hive)
  await CacheService().init();
  
  // 2. Surveillance connexion
  await ConnectivityService().init();
  
  // 3. Synchronisation offline
  await SyncService().init();
  
  // 4. Supabase
  await SupabaseService.initialize();
  
  runApp(const AldiApp());
}
```

---

## 📊 Métriques Ciblées

| Métrique | Objectif | Actuel |
|----------|----------|--------|
| Temps de démarrage | < 3s | ✅ |
| Première page affichée | < 1s (cache) | ✅ |
| Taille image moyenne | < 50 KB (faible) | ✅ |
| Mode offline | Fonctionnel | ✅ |
| Sync automatique | Oui | ✅ |

---

## 🚀 Prochaines Optimisations (Optionnel)

- [ ] Compression images avant upload
- [ ] WebP format pour images
- [ ] Service Worker pour PWA
- [ ] Delta sync (ne sync que les changements)
- [ ] Prefetch des pages probables

---

## 📁 Structure des Fichiers

```
lib/
├── core/
│   ├── services/
│   │   ├── cache_service.dart          # Cache Hive existant
│   │   ├── connectivity_service.dart   # Surveillance réseau
│   │   ├── sync_service.dart           # Sync offline
│   │   └── optimized_supabase_service.dart # Requêtes optimisées
│   └── widgets/
│       └── optimized_widgets.dart      # OptimizedImage, etc.
├── features/
│   └── shared/
│       └── presentation/
│           └── widgets/
│               ├── optimized_product_card.dart
│               ├── paginated_product_list.dart
│               └── optimized_widgets.dart (barrel)
└── main.dart                           # Init des services
```
