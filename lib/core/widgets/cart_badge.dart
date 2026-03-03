import 'package:flutter/material.dart';
import '../../../core/services/cart_service.dart';

/// Widget qui affiche l'icône du panier avec un badge
/// Le badge se met à jour automatiquement quand le panier change
class CartBadge extends StatelessWidget {
  final VoidCallback? onTap;
  final Color? iconColor;
  final double iconSize;
  
  const CartBadge({
    super.key,
    this.onTap,
    this.iconColor,
    this.iconSize = 24,
  });
  
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: CartService().countStream,
      initialData: CartService().itemCount,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        
        return IconButton(
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(
              count > 99 ? '99+' : count.toString(),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              color: iconColor,
              size: iconSize,
            ),
          ),
          onPressed: onTap,
        );
      },
    );
  }
}

/// Version ListenableBuilder pour plus de réactivité
class CartBadgeAnimated extends StatelessWidget {
  final VoidCallback? onTap;
  final Color? iconColor;
  final double iconSize;
  
  const CartBadgeAnimated({
    super.key,
    this.onTap,
    this.iconColor,
    this.iconSize = 24,
  });
  
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CartService(),
      builder: (context, _) {
        final count = CartService().itemCount;
        
        return IconButton(
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(
              count > 99 ? '99+' : count.toString(),
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              color: iconColor,
              size: iconSize,
            ),
          ),
          onPressed: onTap,
        );
      },
    );
  }
}
