# Architecture des Features

Chaque feature dans `lib/features/` suit l'architecture Clean Architecture avec trois couches :

## Structure d'une Feature

```
feature_name/
├── data/
│   ├── datasources/
│   │   ├── feature_remote_datasource.dart
│   │   └── feature_local_datasource.dart
│   ├── models/
│   │   └── feature_model.dart
│   └── repositories/
│       └── feature_repository_impl.dart
│
├── domain/
│   ├── entities/
│   │   └── feature_entity.dart
│   ├── repositories/
│   │   └── feature_repository.dart
│   └── usecases/
│       ├── get_feature.dart
│       ├── create_feature.dart
│       └── update_feature.dart
│
└── presentation/
    ├── bloc/
    │   ├── feature_bloc.dart
    │   ├── feature_event.dart
    │   └── feature_state.dart
    ├── pages/
    │   └── feature_page.dart
    └── widgets/
        └── feature_widget.dart
```

## Couches

### 1. Domain Layer (Logique Métier)
- **Entities** : Objets purs sans logique externe
- **Repositories** : Interfaces définissant les contrats
- **Use Cases** : Logique métier isolée

### 2. Data Layer (Accès aux Données)
- **Models** : Implémentation des entités avec sérialisation
- **Data Sources** : Communication avec API/DB
- **Repository Implementation** : Implémentation des interfaces

### 3. Presentation Layer (UI)
- **BLoC** : Gestion d'état avec flutter_bloc
- **Pages** : Écrans de l'application
- **Widgets** : Composants UI réutilisables

## Flux de Données

```
User Action → Event → BLoC → Use Case → Repository → Data Source → API/DB
                                                              ↓
User Interface ← State ← BLoC ← Use Case ← Repository ← Data Source
```

## Exemple : Feature Products

### Use Case Example
```dart
class GetProducts {
  final ProductRepository repository;
  
  Future<Either<Failure, List<Product>>> call({
    String? category,
    int page = 1,
  }) async {
    return await repository.getProducts(
      category: category,
      page: page,
    );
  }
}
```

### BLoC Example
```dart
class ProductBloc extends Bloc<ProductEvent, ProductState> {
  final GetProducts getProducts;
  
  ProductBloc({required this.getProducts}) : super(ProductInitial()) {
    on<LoadProducts>((event, emit) async {
      emit(ProductLoading());
      final result = await getProducts(category: event.category);
      result.fold(
        (failure) => emit(ProductError(failure.message)),
        (products) => emit(ProductLoaded(products)),
      );
    });
  }
}
```

## Principes

- **Separation of Concerns** : Chaque couche a une responsabilité unique
- **Dependency Inversion** : Les couches internes ne connaissent pas les couches externes
- **Testabilité** : Chaque couche peut être testée indépendamment
- **Maintenabilité** : Code organisé et facile à modifier
