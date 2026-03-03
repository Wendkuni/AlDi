import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/services/live_stream_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/ad_banner_widget.dart';

/// Écran affichant tous les lives : En cours, Manqués, Regardés
class LiveStreamsScreen extends StatefulWidget {
  const LiveStreamsScreen({super.key});

  @override
  State<LiveStreamsScreen> createState() => _LiveStreamsScreenState();
}

class _LiveStreamsScreenState extends State<LiveStreamsScreen>
    with SingleTickerProviderStateMixin {
  final _liveService = LiveStreamService();
  late TabController _tabController;
  
  List<Map<String, dynamic>> _liveLives = [];
  List<Map<String, dynamic>> _missedLives = [];
  List<Map<String, dynamic>> _watchedLives = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadLives();
    
    // Rafraîchir toutes les 15 secondes
    Future.doWhile(() async {
      if (!mounted) return false;
      await Future.delayed(const Duration(seconds: 15));
      if (mounted) await _loadLives();
      return mounted;
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadLives() async {
    final livesData = await _liveService.getLivesWithStatus();
    if (mounted) {
      setState(() {
        _liveLives = livesData['live'] ?? [];
        _missedLives = livesData['missed'] ?? [];
        _watchedLives = livesData['watched'] ?? [];
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text('Lives', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadLives,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          tabs: [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _liveLives.isNotEmpty ? Colors.red : Colors.white70,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Text('En direct'),
                  if (_liveLives.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_liveLives.length}',
                        style: TextStyle(
                          color: AppTheme.primaryColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.history, size: 16, color: Colors.white70),
                  const SizedBox(width: 6),
                  const Text('Manqués'),
                  if (_missedLives.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_missedLives.length}',
                        style: TextStyle(
                          color: AppTheme.primaryColor,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle, size: 16, color: Colors.white70),
                  const SizedBox(width: 6),
                  const Text('Regardés'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: En direct
                _buildLiveTab(),
                // Tab 2: Manqués
                _buildMissedTab(),
                // Tab 3: Regardés
                _buildWatchedTab(),
              ],
            ),
    );
  }

  // ============================================
  // TAB 1: EN DIRECT 🔴
  // ============================================
  Widget _buildLiveTab() {
    if (_liveLives.isEmpty) {
      return Column(
        children: [
          // Bannière publicitaire même si pas de lives
          const AdBannerWidget(
            placement: 'live_streams',
            height: 80,
            margin: EdgeInsets.all(16),
          ),
          Expanded(
            child: _buildEmptyState(
              icon: Icons.live_tv_outlined,
              title: 'Aucun live en cours',
              subtitle: 'Les lives des vendeurs apparaîtront ici',
              color: Colors.red,
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _loadLives,
      child: CustomScrollView(
        slivers: [
          // Bannière publicitaire en haut
          const SliverToBoxAdapter(
            child: AdBannerWidget(
              placement: 'live_streams',
              height: 80,
              margin: EdgeInsets.all(16),
            ),
          ),
          // Grille des lives
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildLiveCard(_liveLives[index]),
                childCount: _liveLives.length,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.75,
              ),
            ),
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
        ],
      ),
    );
  }

  // ============================================
  // TAB 2: MANQUÉS 🟠
  // ============================================
  Widget _buildMissedTab() {
    if (_missedLives.isEmpty) {
      return _buildEmptyState(
        icon: Icons.check_circle_outline,
        title: 'Aucun live manqué',
        subtitle: 'Vous n\'avez manqué aucun live récemment',
        color: Colors.orange,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadLives,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _missedLives.length,
        itemBuilder: (context, index) {
          return _buildMissedCard(_missedLives[index]);
        },
      ),
    );
  }

  // ============================================
  // TAB 3: REGARDÉS ✅
  // ============================================
  Widget _buildWatchedTab() {
    if (_watchedLives.isEmpty) {
      return _buildEmptyState(
        icon: Icons.history,
        title: 'Aucun live regardé',
        subtitle: 'Les lives que vous avez regardés apparaîtront ici',
        color: Colors.green,
      );
    }

    return RefreshIndicator(
      onRefresh: _loadLives,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _watchedLives.length,
        itemBuilder: (context, index) {
          return _buildWatchedCard(_watchedLives[index]);
        },
      ),
    );
  }

  // ============================================
  // WIDGETS
  // ============================================

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: color.withOpacity(0.4)),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(fontSize: 14, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  /// Carte pour les lives EN DIRECT
  Widget _buildLiveCard(Map<String, dynamic> stream) {
    final vendor = stream['vendor'] as Map<String, dynamic>?;
    final shop = stream['shop'] as Map<String, dynamic>?;
    final viewerCount = stream['viewer_count'] as int? ?? 0;

    return GestureDetector(
      onTap: () => context.push('/live/${stream['id']}'),
      child: Card(
        clipBehavior: Clip.antiAlias,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Stack(
          children: [
            // Thumbnail
            Positioned.fill(child: _buildThumbnail(stream['thumbnail_url'])),

            // Gradient overlay
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.7),
                    ],
                  ),
                ),
              ),
            ),

            // LIVE badge
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.red,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'LIVE',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Viewer count
            Positioned(
              top: 8,
              right: 8,
              child: _buildViewerBadge(viewerCount),
            ),

            // Certified badge
            if (shop?['is_certified'] == true)
              Positioned(
                top: 36,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.green,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, size: 10, color: Colors.white),
                      SizedBox(width: 2),
                      Text(
                        'Certifié',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Title and vendor info
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stream['title'] ?? 'Live',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      shop?['name'] ?? vendor?['full_name'] ?? 'Vendeur',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.9),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Carte pour les lives MANQUÉS
  Widget _buildMissedCard(Map<String, dynamic> stream) {
    final vendorName = stream['vendor_name'] as String?;
    final vendorLogo = stream['vendor_logo'] as String?;
    final hasReplay = stream['replay_enabled'] == true && stream['replay_url'] != null;
    final duration = LiveStreamService.formatDuration(stream['duration_seconds']);
    final timeAgo = LiveStreamService.formatRelativeTime(stream['ended_at'] ?? stream['started_at']);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: hasReplay ? () => _watchReplay(stream) : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Thumbnail
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 100,
                      height: 70,
                      child: _buildThumbnail(stream['thumbnail_url'], fit: BoxFit.cover),
                    ),
                  ),
                  // Badge MANQUÉ
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.orange,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'MANQUÉ',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  // Badge Replay disponible
                  if (hasReplay)
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              
              // Infos
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stream['title'] ?? 'Live',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (vendorLogo != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              vendorLogo,
                              width: 20,
                              height: 20,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const Icon(Icons.store, size: 16),
                            ),
                          )
                        else
                          const Icon(Icons.store, size: 16, color: Colors.grey),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            vendorName ?? 'Vendeur',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[600],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.schedule, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          timeAgo,
                          style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                        ),
                        const SizedBox(width: 12),
                        Icon(Icons.timer, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          duration,
                          style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              // Action
              if (hasReplay)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Replay',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                )
              else
                Text(
                  'Pas de replay',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[400],
                    fontStyle: FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Carte pour les lives REGARDÉS
  Widget _buildWatchedCard(Map<String, dynamic> stream) {
    final vendorName = stream['vendor_name'] as String?;
    final vendorLogo = stream['vendor_logo'] as String?;
    final hasReplay = stream['replay_enabled'] == true && stream['replay_url'] != null;
    final duration = LiveStreamService.formatDuration(stream['duration_seconds']);
    final timeAgo = LiveStreamService.formatRelativeTime(stream['ended_at'] ?? stream['started_at']);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: hasReplay ? () => _watchReplay(stream) : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              // Thumbnail avec badge regardé
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: ColorFiltered(
                      colorFilter: ColorFilter.mode(
                        Colors.black.withOpacity(0.1),
                        BlendMode.darken,
                      ),
                      child: SizedBox(
                        width: 100,
                        height: 70,
                        child: _buildThumbnail(stream['thumbnail_url'], fit: BoxFit.cover),
                      ),
                    ),
                  ),
                  // Badge REGARDÉ
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check, size: 10, color: Colors.white),
                          SizedBox(width: 2),
                          Text(
                            'VU',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              
              // Infos
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stream['title'] ?? 'Live',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (vendorLogo != null)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.network(
                              vendorLogo,
                              width: 16,
                              height: 16,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(Icons.store, size: 14, color: Colors.grey[500]),
                            ),
                          )
                        else
                          Icon(Icons.store, size: 14, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            vendorName ?? 'Vendeur',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.schedule, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          timeAgo,
                          style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                        ),
                        const SizedBox(width: 12),
                        Icon(Icons.timer, size: 12, color: Colors.grey[500]),
                        const SizedBox(width: 4),
                        Text(
                          duration,
                          style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              // Revoir
              if (hasReplay)
                IconButton(
                  icon: const Icon(Icons.replay, color: AppTheme.primaryColor),
                  onPressed: () => _watchReplay(stream),
                  tooltip: 'Revoir',
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(String? url, {BoxFit fit = BoxFit.cover}) {
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => Container(
          color: Colors.grey[300],
          child: const Icon(Icons.video_library, size: 40, color: Colors.grey),
        ),
      );
    }
    return Container(
      color: Colors.grey[300],
      child: const Center(
        child: Icon(Icons.video_library, size: 40, color: Colors.grey),
      ),
    );
  }

  Widget _buildViewerBadge(int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.visibility, color: Colors.white, size: 14),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  void _watchReplay(Map<String, dynamic> stream) {
    // Marquer comme replay regardé
    _liveService.markReplayWatched(stream['id']);
    
    // Naviguer vers le replay
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Lecture du replay: ${stream['title']}'),
        action: SnackBarAction(
          label: 'Voir',
          onPressed: () {
            // TODO: Implémenter le lecteur vidéo avec stream['replay_url']
          },
        ),
      ),
    );
  }
}
