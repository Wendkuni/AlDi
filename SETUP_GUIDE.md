# Guide de Démarrage YIIKA

Ce guide vous aidera à configurer et démarrer le projet YIIKA.

## Configuration Supabase

### 1. Créer un projet Supabase

1. Allez sur [supabase.com](https://supabase.com)
2. Créez un compte et un nouveau projet
3. Notez votre `Project URL` et `anon public key`

### 2. Créer les tables

Exécutez ces requêtes SQL dans l'éditeur SQL de Supabase:

```sql
-- Table des utilisateurs
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  email TEXT UNIQUE NOT NULL,
  phone TEXT,
  full_name TEXT NOT NULL,
  user_type TEXT NOT NULL DEFAULT 'customer',
  avatar_url TEXT,
  address TEXT,
  city TEXT,
  region TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  is_active BOOLEAN DEFAULT TRUE,
  metadata JSONB
);

-- Table des produits
CREATE TABLE products (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  price NUMERIC(10,2) NOT NULL,
  category TEXT NOT NULL,
  sub_category TEXT,
  image_urls TEXT[],
  variants JSONB DEFAULT '[]',
  stock_quantity INTEGER NOT NULL DEFAULT 0,
  is_available BOOLEAN DEFAULT TRUE,
  discount NUMERIC(5,2) DEFAULT 0,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  view_count INTEGER DEFAULT 0,
  rating NUMERIC(2,1),
  review_count INTEGER DEFAULT 0,
  metadata JSONB
);

-- Table des commandes
CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  customer_id UUID REFERENCES users(id) ON DELETE CASCADE,
  vendor_id UUID REFERENCES users(id) ON DELETE CASCADE,
  items JSONB NOT NULL,
  total_amount NUMERIC(10,2) NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  payment_method TEXT NOT NULL,
  payment_transaction_id TEXT,
  is_paid BOOLEAN DEFAULT FALSE,
  delivery_type TEXT NOT NULL,
  delivery_address TEXT,
  delivery_point_id UUID,
  tracking_number TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP WITH TIME ZONE,
  delivered_at TIMESTAMP WITH TIME ZONE,
  metadata JSONB
);

-- Table des paiements
CREATE TABLE payments (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  amount NUMERIC(10,2) NOT NULL,
  payment_method TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  transaction_id TEXT,
  phone_number TEXT,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
  completed_at TIMESTAMP WITH TIME ZONE,
  metadata JSONB
);

-- Table des catégories
CREATE TABLE categories (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL UNIQUE,
  description TEXT,
  icon_url TEXT,
  parent_id UUID REFERENCES categories(id),
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table des points de livraison
CREATE TABLE delivery_points (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name TEXT NOT NULL,
  address TEXT NOT NULL,
  city TEXT NOT NULL,
  region TEXT,
  latitude NUMERIC(10,8),
  longitude NUMERIC(11,8),
  phone TEXT,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Indexes pour améliorer les performances
CREATE INDEX idx_products_vendor ON products(vendor_id);
CREATE INDEX idx_products_category ON products(category);
CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_vendor ON orders(vendor_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_payments_order ON payments(order_id);
CREATE INDEX idx_payments_status ON payments(status);
```

### 3. Configurer Row Level Security (RLS)

```sql
-- Activer RLS sur toutes les tables
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE products ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE payments ENABLE ROW LEVEL SECURITY;

-- Politiques pour users
CREATE POLICY "Users can view their own profile" ON users
  FOR SELECT USING (auth.uid() = id);

CREATE POLICY "Users can update their own profile" ON users
  FOR UPDATE USING (auth.uid() = id);

-- Politiques pour products
CREATE POLICY "Anyone can view available products" ON products
  FOR SELECT USING (is_available = TRUE);

CREATE POLICY "Vendors can insert their own products" ON products
  FOR INSERT WITH CHECK (auth.uid() = vendor_id);

CREATE POLICY "Vendors can update their own products" ON products
  FOR UPDATE USING (auth.uid() = vendor_id);

CREATE POLICY "Vendors can delete their own products" ON products
  FOR DELETE USING (auth.uid() = vendor_id);

-- Politiques pour orders
CREATE POLICY "Users can view their own orders" ON orders
  FOR SELECT USING (auth.uid() = customer_id OR auth.uid() = vendor_id);

CREATE POLICY "Customers can create orders" ON orders
  FOR INSERT WITH CHECK (auth.uid() = customer_id);

CREATE POLICY "Vendors can update order status" ON orders
  FOR UPDATE USING (auth.uid() = vendor_id);

-- Politiques pour payments
CREATE POLICY "Users can view their own payments" ON payments
  FOR SELECT USING (auth.uid() = user_id);
```

### 4. Insérer des données de test

```sql
-- Insérer des catégories
INSERT INTO categories (name, description) VALUES
  ('Vestimentaire', 'Vêtements, chaussures, accessoires'),
  ('Cuisine', 'Ustensiles, ingrédients, électroménager'),
  ('Électronique', 'Téléphones, ordinateurs, accessoires'),
  ('Maison & Jardin', 'Meubles, décoration, jardinage'),
  ('Sport & Loisirs', 'Équipements sportifs, jeux'),
  ('Santé & Beauté', 'Cosmétiques, hygiène, bien-être');
```

## Configuration de l'Application

### 1. Mettre à jour les constantes

Ouvrez `lib/core/constants/app_constants.dart` et remplacez:

```dart
static const String supabaseUrl = 'VOTRE_SUPABASE_URL';
static const String supabaseAnonKey = 'VOTRE_SUPABASE_ANON_KEY';
```

### 2. Configuration Android

Dans `android/app/build.gradle`, vérifiez que:

```gradle
android {
    compileSdkVersion 34
    
    defaultConfig {
        minSdkVersion 21
        targetSdkVersion 34
    }
}
```

### 3. Configuration iOS

Dans `ios/Podfile`, vérifiez que:

```ruby
platform :ios, '12.0'
```

### 4. Permissions

#### Android (`android/app/src/main/AndroidManifest.xml`)
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
```

#### iOS (`ios/Runner/Info.plist`)
```xml
<key>NSCameraUsageDescription</key>
<string>YIIKA a besoin d'accéder à votre caméra pour scanner les produits</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>YIIKA a besoin de votre localisation pour la livraison</string>
```

## Exécution

```bash
# Installer les dépendances
flutter pub get

# Lancer en mode debug
flutter run

# Lancer sur un appareil spécifique
flutter run -d <device_id>

# Voir les appareils disponibles
flutter devices
```

## Prochaines Étapes

1. Configurer les services de paiement mobile
2. Tester l'authentification
3. Créer un compte vendeur
4. Ajouter des produits
5. Tester le processus de commande

## Problèmes Courants

### Erreur Supabase
- Vérifiez que les clés sont correctes
- Assurez-vous que RLS est configuré

### Erreur de build
```bash
flutter clean
flutter pub get
flutter run
```

### Problèmes de permissions
- Vérifiez les fichiers AndroidManifest.xml et Info.plist
