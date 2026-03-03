import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/services/connectivity_service.dart';
import '../../../../core/services/optimized_supabase_service.dart';
import 'optimized_product_card.dart';

/// Liste de produits paginée avec lazy loading et cache
class PaginatedProductList extends StatefulWidget {
  final String? categoryId;
  final String? vendorId;
  final String? searchQuery;
  final String? filter; // 'featured', 'new', 'popular'
  final bool showFilters;
  final EdgeInsets? padding;
  
  const PaginatedProductList({
    super.key,
    this.categoryId,
    this.vendorId,
    this.searchQuery,
    this.filter,
    this.showFilters = false,
    this.padding,
  });
  
  @override
  State<PaginatedProductList> createState() => _PaginatedProductListState();
}

class _PaginatedProductListState extends State<PaginatedProductList> {
  final _scrollController = ScrollController();
  final _optimizedService = OptimizedSupabaseService();
  final _connectivity = ConnectivityService();
  
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  int _currentPage = 0;
  String? _error;
  
  // Filtres
  String _sortBy = 'created_at';
  bool _sortAscending = false;
  RangeValues? _priceRange;
  
  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadProducts();
  }
  
  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
  
  @override
  void didUpdateWidget(PaginatedProductList oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Recharger si les paramètres changent
    if (oldWidget.categoryId != widget.categoryId ||
        oldWidget.vendorId != widget.vendorId ||
        oldWidget.searchQuery != widget.searchQuery ||
        oldWidget.filter != widget.filter) {
      _resetAndLoad();
    }
  }
  
  void _onScroll() {
    // Charger plus quand on approche de la fin (80%)
    if (_scrollController.position.pixels >= 
        _scrollController.position.maxScrollExtent * 0.8) {
      _loadMoreProducts();
    }
  }
  
  String get _cacheKey {
    final parts = ['products'];
    if (widget.categoryId != null) parts.add('cat_${widget.categoryId}');
    if (widget.vendorId != null) parts.add('vendor_${widget.vendorId}');
    if (widget.searchQuery != null) parts.add('search_${widget.searchQuery}');
    if (widget.filter != null) parts.add('filter_${widget.filter}');
    parts.add('sort_${_sortBy}_$_sortAscending');
    parts.add('page_$_currentPage');
    return parts.join('_');
  }
  
  void _resetAndLoad() {
    setState(() {
      _products.clear();
      _currentPage = 0;
      _hasMore = true;
      _error = null;
    });
    _loadProducts();
  }
  
  Future<void> _loadProducts({bool refresh = false}) async {
    if (_isLoading && !refresh) return;
    
    setState(() {
      _isLoading = true;
      _error = null;
    });
    
    try {
      final quality = _connectivity.currentQuality;
      final pageSize = quality.pageSize;
      
      // Déterminer le tri selon le filtre
      String orderBy = _sortBy;
      bool ascending = _sortAscending;
      
      if (widget.filter == 'featured') {
        orderBy = 'view_count';
        ascending = false;
      } else if (widget.filter == 'new') {
        orderBy = 'created_at';
        ascending = false;
      } else if (widget.filter == 'popular') {
        orderBy = 'rating';
        ascending = false;
      }
      
      // Construire les filtres
      final filters = <String, dynamic>{
        'is_available': true,
      };
      if (widget.categoryId != null) {
        filters['category_id'] = widget.categoryId;
      }
      if (widget.vendorId != null) {
        filters['vendor_id'] = widget.vendorId;
      }
      
      final data = await _optimizedService.fetchWithCacheFirst(
        table: 'products',
        cacheKey: _cacheKey,
        select: 'id, name, price, discount, image_urls, rating, view_count, created_at, vendor_id, shop:shops(id, name, is_certified)',
        filters: filters,
        orderBy: orderBy,
        ascending: ascending,
        limit: pageSize,
        cacheDuration: const Duration(minutes: 5),
      );
      
      // Filtrer par recherche si spécifié (côté client pour la recherche locale)
      List<Map<String, dynamic>> filteredData = data;
      if (widget.searchQuery != null && widget.searchQuery!.isNotEmpty) {
        final query = widget.searchQuery!.toLowerCase();
        filteredData = data.where((p) {
          final name = (p['name'] as String? ?? '').toLowerCase();
          return name.contains(query);
        }).toList();
      }
      
      // Filtrer par prix si spécifié
      if (_priceRange != null) {
        filteredData = filteredData.where((p) {
          final price = (p['price'] as num?)?.toDouble() ?? 0;
          return price >= _priceRange!.start && price <= _priceRange!.end;
        }).toList();
      }
      
      if (mounted) {
        setState(() {
          _products = filteredData;
          _hasMore = data.length >= pageSize;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }
  
  Future<void> _loadMoreProducts() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    
    setState(() => _isLoadingMore = true);
    
    try {
      final quality = _connectivity.currentQuality;
      final pageSize = quality.pageSize;
      _currentPage++;
      
      // Déterminer le tri
      String orderBy = _sortBy;
      bool ascending = _sortAscending;
      
      if (widget.filter == 'featured') {
        orderBy = 'view_count';
        ascending = false;
      } else if (widget.filter == 'new') {
        orderBy = 'created_at';
        ascending = false;
      } else if (widget.filter == 'popular') {
        orderBy = 'rating';
        ascending = false;
      }
      
      final filters = <String, dynamic>{
        'is_available': true,
      };
      if (widget.categoryId != null) {
        filters['category_id'] = widget.categoryId;
      }
      if (widget.vendorId != null) {
        filters['vendor_id'] = widget.vendorId;
      }
      
      final data = await _optimizedService.fetchWithCacheFirst(
        table: 'products',
        cacheKey: _cacheKey,
        select: 'id, name, price, discount, image_urls, rating, view_count, created_at, vendor_id, shop:shops(id, name, is_certified)',
        filters: filters,
        orderBy: orderBy,
        ascending: ascending,
        limit: pageSize,
        cacheDuration: const Duration(minutes: 5),
      );
      
      if (mounted) {
        setState(() {
          // Éviter les doublons
          final existingIds = _products.map((p) => p['id']).toSet();
          final newProducts = data.where((p) => !existingIds.contains(p['id'])).toList();
          _products.addAll(newProducts);
          _hasMore = data.length >= pageSize;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingMore = false;
          _currentPage--; // Réinitialiser la page en cas d'erreur
        });
      }
    }
  }
  
  Future<void> _refresh() async {
    _currentPage = 0;
    await _loadProducts(refresh: true);
  }
  
  void _showSortOptions() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.access_time),
              title: const Text('Plus récents'),
              selected: _sortBy == 'created_at' && !_sortAscending,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _sortBy = 'created_at';
                  _sortAscending = false;
                });
                _resetAndLoad();
              },
            ),
            ListTile(
              leading: const Icon(Icons.arrow_downward),
              title: const Text('Prix croissant'),
              selected: _sortBy == 'price' && _sortAscending,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _sortBy = 'price';
                  _sortAscending = true;
                });
                _resetAndLoad();
              },
            ),
            ListTile(
              leading: const Icon(Icons.arrow_upward),
              title: const Text('Prix décroissant'),
              selected: _sortBy == 'price' && !_sortAscending,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _sortBy = 'price';
                  _sortAscending = false;
                });
                _resetAndLoad();
              },
            ),
            ListTile(
              leading: const Icon(Icons.star),
              title: const Text('Meilleures notes'),
              selected: _sortBy == 'rating' && !_sortAscending,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _sortBy = 'rating';
                  _sortAscending = false;
                });
                _resetAndLoad();
              },
            ),
            ListTile(
              leading: const Icon(Icons.trending_up),
              title: const Text('Plus populaires'),
              selected: _sortBy == 'view_count' && !_sortAscending,
              onTap: () {
                Navigator.pop(context);
                setState(() {
                  _sortBy = 'view_count';
                  _sortAscending = false;
                });
                _resetAndLoad();
              },
            ),
          ],
        ),
      ),
    );
  }
  
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Barre de filtres
        if (widget.showFilters) _buildFiltersBar(),
        
        // Contenu
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: _buildContent(),
          ),
        ),
      ],
    );
  }
  
  Widget _buildFiltersBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Compteur de résultats
          Text(
            '${_products.length} produits',
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 13,
            ),
          ),
          const Spacer(),
          // Bouton de tri
          TextButton.icon(
            onPressed: _showSortOptions,
            icon: const Icon(Icons.sort, size: 18),
            label: const Text('Trier'),
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey[700],
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildContent() {
    if (_isLoading && _products.isEmpty) {
      return const ProductsGridSkeleton(itemCount: 6);
    }
    
    if (_error != null && _products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'Impossible de charger les produits',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _loadProducts,
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    
    if (_products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey[400]),
              const SizedBox(height: 16),
              Text(
                'Aucun produit trouvé',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      );
    }
    
    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        // Grille de produits
        SliverPadding(
          padding: widget.padding ?? const EdgeInsets.all(16),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.75,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                return OptimizedProductCard(product: _products[index]);
              },
              childCount: _products.length,
            ),
          ),
        ),
        
        // Indicateur de chargement en bas
        if (_isLoadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          ),
        
        // Message fin de liste
        if (!_hasMore && _products.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Fin des résultats',
                  style: TextStyle(
                    color: Colors.grey[500],
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
