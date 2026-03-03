import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../services/ads_service.dart';
import '../theme/app_theme.dart';

/// Widget réutilisable pour afficher des bannières publicitaires
/// Peut être utilisé partout dans l'application selon le placement
class AdBannerWidget extends StatefulWidget {
  /// L'emplacement de la publicité (home_banner, products_page, checkout, etc.)
  final String placement;
  
  /// Hauteur de la bannière (par défaut 120)
  final double height;
  
  /// Afficher en carousel si plusieurs pubs
  final bool showAsCarousel;
  
  /// Marge autour de la bannière
  final EdgeInsets margin;
  
  /// Callback quand une pub est cliquée
  final Function(Map<String, dynamic>)? onAdTap;

  const AdBannerWidget({
    super.key,
    required this.placement,
    this.height = 120,
    this.showAsCarousel = false,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    this.onAdTap,
  });

  @override
  State<AdBannerWidget> createState() => _AdBannerWidgetState();
}

class _AdBannerWidgetState extends State<AdBannerWidget> {
  final _adsService = AdsService();
  List<Map<String, dynamic>> _ads = [];
  bool _isLoading = true;
  int _currentIndex = 0;
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _loadAds();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadAds() async {
    try {
      final ads = await _adsService.getActiveAds(widget.placement);
      if (mounted) {
        setState(() {
          _ads = ads;
          _isLoading = false;
        });
        
        // Auto-scroll si carousel avec plusieurs pubs
        if (widget.showAsCarousel && ads.length > 1) {
          _startAutoScroll();
        }
      }
    } catch (e) {
      debugPrint('Error loading ads for ${widget.placement}: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _startAutoScroll() {
    Future.delayed(const Duration(seconds: 5), () {
      if (!mounted || !_pageController.hasClients || _ads.length <= 1) return;
      final nextPage = (_currentIndex + 1) % _ads.length;
      _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
      _startAutoScroll();
    });
  }

  void _handleAdTap(Map<String, dynamic> ad) {
    // Enregistrer le clic
    _adsService.recordClick(ad['id']);
    
    // Callback personnalisé
    if (widget.onAdTap != null) {
      widget.onAdTap!(ad);
      return;
    }
    
    // Navigation par défaut
    final targetUrl = ad['target_url'] as String?;
    if (targetUrl != null && targetUrl.isNotEmpty && targetUrl.startsWith('/')) {
      context.push(targetUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return SizedBox(height: widget.height);
    }

    if (_ads.isEmpty) {
      return const SizedBox.shrink();
    }

    // Une seule pub ou pas de carousel
    if (_ads.length == 1 || !widget.showAsCarousel) {
      return Padding(
        padding: widget.margin,
        child: _buildAdBanner(_ads.first),
      );
    }

    // Carousel de plusieurs pubs
    return Container(
      height: widget.height,
      margin: widget.margin,
      child: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            onPageChanged: (index) => setState(() => _currentIndex = index),
            itemCount: _ads.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: _buildAdBanner(_ads[index]),
            ),
          ),
          // Indicateurs
          if (_ads.length > 1)
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_ads.length, (index) {
                  return Container(
                    width: _currentIndex == index ? 16 : 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: _currentIndex == index 
                          ? Colors.white 
                          : Colors.white.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAdBanner(Map<String, dynamic> ad) {
    return GestureDetector(
      onTap: () => _handleAdTap(ad),
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Image de la publicité
              CachedNetworkImage(
                imageUrl: ad['image_url'] ?? '',
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  color: Colors.grey[200],
                  child: const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => Container(
                  color: AppTheme.primaryColor.withOpacity(0.8),
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.campaign, color: Colors.white, size: 32),
                        const SizedBox(height: 4),
                        Text(
                          ad['title'] ?? 'Publicité',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Overlay avec titre si présent
              if (ad['title'] != null && (ad['title'] as String).isNotEmpty)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.7),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Text(
                      ad['title'] ?? '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              // Badge "Pub" discret
              Positioned(
                top: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Sponsorisé',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Widget pour afficher une pub entre les éléments d'une liste
class AdBannerInList extends StatelessWidget {
  final String placement;
  final double height;

  const AdBannerInList({
    super.key,
    required this.placement,
    this.height = 100,
  });

  @override
  Widget build(BuildContext context) {
    return AdBannerWidget(
      placement: placement,
      height: height,
      showAsCarousel: false,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }
}
