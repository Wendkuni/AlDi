import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/connectivity_service.dart';

/// Widget d'image optimisé avec cache et qualité adaptative
class OptimizedImage extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final BorderRadius? borderRadius;
  final bool enableMemoryCache;
  
  const OptimizedImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.borderRadius,
    this.enableMemoryCache = true,
  });
  
  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _buildPlaceholder();
    }
    
    // Optimiser l'URL selon la qualité de connexion
    final optimizedUrl = _getOptimizedUrl(imageUrl!);
    
    Widget image = CachedNetworkImage(
      imageUrl: optimizedUrl,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: width?.toInt(),
      memCacheHeight: height?.toInt(),
      maxWidthDiskCache: 800,
      maxHeightDiskCache: 800,
      fadeInDuration: const Duration(milliseconds: 200),
      fadeOutDuration: const Duration(milliseconds: 200),
      placeholder: (context, url) => placeholder ?? _buildLoadingPlaceholder(),
      errorWidget: (context, url, error) => errorWidget ?? _buildErrorWidget(),
      // Cache en mémoire conditionnel
      cacheKey: enableMemoryCache ? null : 'no_mem_$optimizedUrl',
    );
    
    if (borderRadius != null) {
      image = ClipRRect(
        borderRadius: borderRadius!,
        child: image,
      );
    }
    
    return image;
  }
  
  /// Optimiser l'URL pour Supabase Storage
  String _getOptimizedUrl(String url) {
    // Si c'est une URL Supabase Storage, ajouter les paramètres de transformation
    if (url.contains('supabase') && url.contains('/storage/')) {
      final quality = ConnectivityService().currentQuality;
      final maxSize = quality.maxImageSize;
      
      // Utiliser l'API de transformation d'image de Supabase
      if (!url.contains('?')) {
        return '$url?width=$maxSize&quality=${quality.imageQuality}';
      } else if (!url.contains('width=')) {
        return '$url&width=$maxSize&quality=${quality.imageQuality}';
      }
    }
    return url;
  }
  
  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: borderRadius,
      ),
      child: Icon(
        Icons.image_outlined,
        color: Colors.grey[400],
        size: (width ?? 50) * 0.4,
      ),
    );
  }
  
  Widget _buildLoadingPlaceholder() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: borderRadius,
      ),
      child: const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
          ),
        ),
      ),
    );
  }
  
  Widget _buildErrorWidget() {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: borderRadius,
      ),
      child: Icon(
        Icons.broken_image_outlined,
        color: Colors.grey[400],
        size: (width ?? 50) * 0.4,
      ),
    );
  }
}

/// Widget de liste optimisée avec lazy loading
class OptimizedList<T> extends StatefulWidget {
  final Future<List<T>> Function(int page, int pageSize) fetchData;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final Widget? emptyWidget;
  final Widget? loadingWidget;
  final Widget? errorWidget;
  final EdgeInsets? padding;
  final ScrollController? scrollController;
  final bool shrinkWrap;
  final ScrollPhysics? physics;
  
  const OptimizedList({
    super.key,
    required this.fetchData,
    required this.itemBuilder,
    this.emptyWidget,
    this.loadingWidget,
    this.errorWidget,
    this.padding,
    this.scrollController,
    this.shrinkWrap = false,
    this.physics,
  });
  
  @override
  State<OptimizedList<T>> createState() => _OptimizedListState<T>();
}

class _OptimizedListState<T> extends State<OptimizedList<T>> {
  final List<T> _items = [];
  bool _isLoading = false;
  bool _hasMore = true;
  bool _hasError = false;
  int _currentPage = 0;
  late ScrollController _scrollController;
  
  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
    _loadMore();
  }
  
  @override
  void dispose() {
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }
  
  void _onScroll() {
    if (_scrollController.position.pixels >= 
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }
  
  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;
    
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    
    try {
      final pageSize = ConnectivityService().currentQuality.pageSize;
      if (pageSize == 0) {
        // Pas de connexion, arrêter
        setState(() => _isLoading = false);
        return;
      }
      
      final newItems = await widget.fetchData(_currentPage, pageSize);
      
      setState(() {
        _items.addAll(newItems);
        _currentPage++;
        _hasMore = newItems.length >= pageSize;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _hasError = true;
        _isLoading = false;
      });
    }
  }
  
  Future<void> _refresh() async {
    _items.clear();
    _currentPage = 0;
    _hasMore = true;
    await _loadMore();
  }
  
  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && _isLoading) {
      return widget.loadingWidget ?? const Center(
        child: CircularProgressIndicator(),
      );
    }
    
    if (_items.isEmpty && _hasError) {
      return widget.errorWidget ?? Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text('Erreur de chargement'),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _loadMore,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }
    
    if (_items.isEmpty) {
      return widget.emptyWidget ?? const Center(
        child: Text('Aucun élément'),
      );
    }
    
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        controller: _scrollController,
        padding: widget.padding,
        shrinkWrap: widget.shrinkWrap,
        physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          return widget.itemBuilder(context, _items[index], index);
        },
      ),
    );
  }
}

/// Widget de grille optimisée
class OptimizedGrid<T> extends StatefulWidget {
  final Future<List<T>> Function(int page, int pageSize) fetchData;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final int crossAxisCount;
  final double childAspectRatio;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final Widget? emptyWidget;
  final EdgeInsets? padding;
  
  const OptimizedGrid({
    super.key,
    required this.fetchData,
    required this.itemBuilder,
    this.crossAxisCount = 2,
    this.childAspectRatio = 0.7,
    this.mainAxisSpacing = 8,
    this.crossAxisSpacing = 8,
    this.emptyWidget,
    this.padding,
  });
  
  @override
  State<OptimizedGrid<T>> createState() => _OptimizedGridState<T>();
}

class _OptimizedGridState<T> extends State<OptimizedGrid<T>> {
  final List<T> _items = [];
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _hasMore = true;
  int _currentPage = 0;
  
  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadMore();
  }
  
  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }
  
  void _onScroll() {
    if (_scrollController.position.pixels >= 
        _scrollController.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }
  
  Future<void> _loadMore() async {
    if (_isLoading || !_hasMore) return;
    
    setState(() => _isLoading = true);
    
    try {
      final pageSize = ConnectivityService().currentQuality.pageSize;
      if (pageSize == 0) {
        setState(() => _isLoading = false);
        return;
      }
      
      final newItems = await widget.fetchData(_currentPage, pageSize);
      
      setState(() {
        _items.addAll(newItems);
        _currentPage++;
        _hasMore = newItems.length >= pageSize;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }
  
  Future<void> _refresh() async {
    _items.clear();
    _currentPage = 0;
    _hasMore = true;
    await _loadMore();
  }
  
  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty && _isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    
    if (_items.isEmpty) {
      return widget.emptyWidget ?? const Center(child: Text('Aucun élément'));
    }
    
    return RefreshIndicator(
      onRefresh: _refresh,
      child: GridView.builder(
        controller: _scrollController,
        padding: widget.padding,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: widget.crossAxisCount,
          childAspectRatio: widget.childAspectRatio,
          mainAxisSpacing: widget.mainAxisSpacing,
          crossAxisSpacing: widget.crossAxisSpacing,
        ),
        itemCount: _items.length + (_hasMore ? widget.crossAxisCount : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          return widget.itemBuilder(context, _items[index], index);
        },
      ),
    );
  }
}

/// Indicateur de connexion à afficher en haut de l'écran
class ConnectionIndicator extends StatelessWidget {
  const ConnectionIndicator({super.key});
  
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ConnectionQuality>(
      stream: ConnectivityService().qualityStream,
      initialData: ConnectivityService().currentQuality,
      builder: (context, snapshot) {
        final quality = snapshot.data ?? ConnectionQuality.good;
        
        if (quality == ConnectionQuality.good) {
          return const SizedBox.shrink();
        }
        
        Color bgColor;
        String message;
        IconData icon;
        
        switch (quality) {
          case ConnectionQuality.none:
            bgColor = Colors.red;
            message = 'Hors ligne';
            icon = Icons.wifi_off;
            break;
          case ConnectionQuality.poor:
            bgColor = Colors.orange;
            message = 'Connexion faible';
            icon = Icons.signal_wifi_4_bar;
            break;
          case ConnectionQuality.moderate:
            bgColor = Colors.amber;
            message = 'Connexion moyenne';
            icon = Icons.signal_wifi_4_bar;
            break;
          default:
            return const SizedBox.shrink();
        }
        
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          color: bgColor,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: Colors.white),
              const SizedBox(width: 6),
              Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
