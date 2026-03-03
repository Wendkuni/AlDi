import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Liste paginée avec lazy loading et infinite scroll
/// Charge les données par lots quand l'utilisateur scroll
class PaginatedListView<T> extends StatefulWidget {
  /// Fonction pour charger les données
  /// Retourne une liste d'items, prend offset et limit en paramètre
  final Future<List<T>> Function(int offset, int limit) fetchData;

  /// Builder pour chaque item
  final Widget Function(BuildContext context, T item, int index) itemBuilder;

  /// Nombre d'items à charger par page
  final int pageSize;

  /// Widget affiché pendant le chargement initial
  final Widget? loadingWidget;

  /// Widget affiché quand la liste est vide
  final Widget? emptyWidget;

  /// Widget affiché en cas d'erreur
  final Widget Function(String error, VoidCallback retry)? errorWidget;

  /// Padding de la liste
  final EdgeInsets? padding;

  /// Espacement entre les items
  final double itemSpacing;

  /// Séparateur entre les items
  final Widget? separator;

  /// ScrollController externe (optionnel)
  final ScrollController? scrollController;

  /// Callback appelé quand les données sont chargées
  final void Function(List<T> items)? onDataLoaded;

  /// Header widget au dessus de la liste
  final Widget? header;

  /// Seuil de déclenchement du chargement (en pixels avant la fin)
  final double loadThreshold;

  /// Afficher un RefreshIndicator pour pull-to-refresh
  final bool enablePullToRefresh;

  const PaginatedListView({
    super.key,
    required this.fetchData,
    required this.itemBuilder,
    this.pageSize = 20,
    this.loadingWidget,
    this.emptyWidget,
    this.errorWidget,
    this.padding,
    this.itemSpacing = 0,
    this.separator,
    this.scrollController,
    this.onDataLoaded,
    this.header,
    this.loadThreshold = 200,
    this.enablePullToRefresh = true,
  });

  @override
  State<PaginatedListView<T>> createState() => _PaginatedListViewState<T>();
}

class _PaginatedListViewState<T> extends State<PaginatedListView<T>> {
  late ScrollController _scrollController;
  List<T> _items = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMoreData = true;
  String? _error;
  int _currentOffset = 0;

  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
    _loadInitialData();
  }

  @override
  void dispose() {
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;

    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    final threshold = maxScroll - widget.loadThreshold;

    if (currentScroll >= threshold && !_isLoadingMore && _hasMoreData) {
      _loadMoreData();
    }
  }

  Future<void> _loadInitialData() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await widget.fetchData(0, widget.pageSize);

      if (mounted) {
        setState(() {
          _items = items;
          _currentOffset = items.length;
          _hasMoreData = items.length >= widget.pageSize;
          _isLoading = false;
        });

        widget.onDataLoaded?.call(items);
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

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMoreData) return;

    setState(() => _isLoadingMore = true);

    try {
      final newItems = await widget.fetchData(_currentOffset, widget.pageSize);

      if (mounted) {
        setState(() {
          _items.addAll(newItems);
          _currentOffset += newItems.length;
          _hasMoreData = newItems.length >= widget.pageSize;
          _isLoadingMore = false;
        });

        widget.onDataLoaded?.call(_items);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingMore = false);
        // Afficher une snackbar d'erreur plutôt que bloquer
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de chargement: $e'),
            action: SnackBarAction(
              label: 'Réessayer',
              onPressed: _loadMoreData,
            ),
          ),
        );
      }
    }
  }

  Future<void> _refresh() async {
    _currentOffset = 0;
    _hasMoreData = true;
    await _loadInitialData();
  }

  @override
  Widget build(BuildContext context) {
    // Chargement initial
    if (_isLoading && _items.isEmpty) {
      return widget.loadingWidget ?? _buildDefaultLoading();
    }

    // Erreur initiale
    if (_error != null && _items.isEmpty) {
      return widget.errorWidget?.call(_error!, _loadInitialData) ??
          _buildDefaultError();
    }

    // Liste vide
    if (_items.isEmpty && !_isLoading) {
      return widget.emptyWidget ?? _buildDefaultEmpty();
    }

    // Liste avec données
    Widget listView = ListView.builder(
      controller: _scrollController,
      padding: widget.padding,
      itemCount: _items.length + (_hasMoreData ? 1 : 0) + (widget.header != null ? 1 : 0),
      itemBuilder: (context, index) {
        // Header
        if (widget.header != null && index == 0) {
          return widget.header!;
        }

        final itemIndex = widget.header != null ? index - 1 : index;

        // Indicateur de chargement en bas
        if (itemIndex >= _items.length) {
          return _buildLoadingMoreIndicator();
        }

        // Item
        Widget item = widget.itemBuilder(context, _items[itemIndex], itemIndex);

        // Ajouter espacement ou séparateur
        if (widget.separator != null && itemIndex < _items.length - 1) {
          item = Column(
            children: [item, widget.separator!],
          );
        } else if (widget.itemSpacing > 0 && itemIndex < _items.length - 1) {
          item = Padding(
            padding: EdgeInsets.only(bottom: widget.itemSpacing),
            child: item,
          );
        }

        return item;
      },
    );

    // Pull to refresh
    if (widget.enablePullToRefresh) {
      listView = RefreshIndicator(
        onRefresh: _refresh,
        color: AppTheme.primaryColor,
        child: listView,
      );
    }

    return listView;
  }

  Widget _buildDefaultLoading() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: CircularProgressIndicator(),
      ),
    );
  }

  Widget _buildDefaultError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red[300]),
            const SizedBox(height: 16),
            Text(
              'Une erreur est survenue',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.grey[700],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error ?? 'Erreur inconnue',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadInitialData,
              icon: const Icon(Icons.refresh),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDefaultEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 64, color: Colors.grey[300]),
            const SizedBox(height: 16),
            Text(
              'Aucun élément',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.grey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingMoreIndicator() {
    return Container(
      padding: const EdgeInsets.all(16),
      alignment: Alignment.center,
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(AppTheme.primaryColor),
        ),
      ),
    );
  }
}

/// Grille paginée avec lazy loading
class PaginatedGridView<T> extends StatefulWidget {
  final Future<List<T>> Function(int offset, int limit) fetchData;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;
  final int pageSize;
  final int crossAxisCount;
  final double childAspectRatio;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final Widget? loadingWidget;
  final Widget? emptyWidget;
  final EdgeInsets? padding;
  final bool enablePullToRefresh;
  final Widget? header;

  const PaginatedGridView({
    super.key,
    required this.fetchData,
    required this.itemBuilder,
    this.pageSize = 20,
    this.crossAxisCount = 2,
    this.childAspectRatio = 0.75,
    this.crossAxisSpacing = 12,
    this.mainAxisSpacing = 12,
    this.loadingWidget,
    this.emptyWidget,
    this.padding,
    this.enablePullToRefresh = true,
    this.header,
  });

  @override
  State<PaginatedGridView<T>> createState() => _PaginatedGridViewState<T>();
}

class _PaginatedGridViewState<T> extends State<PaginatedGridView<T>> {
  final ScrollController _scrollController = ScrollController();
  List<T> _items = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasMoreData = true;
  String? _error;
  int _currentOffset = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadInitialData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;

    if (currentScroll >= maxScroll - 200 && !_isLoadingMore && _hasMoreData) {
      _loadMoreData();
    }
  }

  Future<void> _loadInitialData() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final items = await widget.fetchData(0, widget.pageSize);
      if (mounted) {
        setState(() {
          _items = items;
          _currentOffset = items.length;
          _hasMoreData = items.length >= widget.pageSize;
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

  Future<void> _loadMoreData() async {
    if (_isLoadingMore || !_hasMoreData) return;

    setState(() => _isLoadingMore = true);

    try {
      final newItems = await widget.fetchData(_currentOffset, widget.pageSize);
      if (mounted) {
        setState(() {
          _items.addAll(newItems);
          _currentOffset += newItems.length;
          _hasMoreData = newItems.length >= widget.pageSize;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  Future<void> _refresh() async {
    _currentOffset = 0;
    _hasMoreData = true;
    await _loadInitialData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _items.isEmpty) {
      return widget.loadingWidget ?? const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _items.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Erreur: $_error'),
            ElevatedButton(
              onPressed: _loadInitialData,
              child: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }

    if (_items.isEmpty) {
      return widget.emptyWidget ?? const Center(child: Text('Aucun élément'));
    }

    Widget content = CustomScrollView(
      controller: _scrollController,
      slivers: [
        if (widget.header != null)
          SliverToBoxAdapter(child: widget.header!),
        SliverPadding(
          padding: widget.padding ?? EdgeInsets.zero,
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: widget.crossAxisCount,
              childAspectRatio: widget.childAspectRatio,
              crossAxisSpacing: widget.crossAxisSpacing,
              mainAxisSpacing: widget.mainAxisSpacing,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => widget.itemBuilder(context, _items[index], index),
              childCount: _items.length,
            ),
          ),
        ),
        if (_isLoadingMore || _hasMoreData)
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(16),
              alignment: Alignment.center,
              child: _isLoadingMore
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );

    if (widget.enablePullToRefresh) {
      content = RefreshIndicator(
        onRefresh: _refresh,
        child: content,
      );
    }

    return content;
  }
}
