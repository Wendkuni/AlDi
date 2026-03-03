import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class OrderTrackingWidget extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback? onConfirmDelivery;
  final VoidCallback? onCancelOrder;
  final VoidCallback? onContactVendor;

  const OrderTrackingWidget({
    super.key,
    required this.order,
    this.onConfirmDelivery,
    this.onCancelOrder,
    this.onContactVendor,
  });

  @override
  Widget build(BuildContext context) {
    final status = order['status'] as String;
    final deliveryMode = order['delivery_mode'] as String? ?? 'delivery';
    final expiresAt = order['expires_at'] != null
        ? DateTime.parse(order['expires_at'])
        : null;
    final deliveredAt = order['delivered_at'] != null
        ? DateTime.parse(order['delivered_at'])
        : null;
    final confirmationDeadline = order['confirmation_deadline'] != null
        ? DateTime.parse(order['confirmation_deadline'])
        : null;
    final autoConfirmedAt = order['auto_confirmed_at'] as String?;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec numéro de commande
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Commande #${order['id'].toString().substring(0, 8)}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              _buildStatusChip(status),
            ],
          ),

          const SizedBox(height: 16),

          // Timeline de suivi
          _buildTrackingTimeline(status, deliveryMode),

          const SizedBox(height: 16),

          // Temps restant si applicable (avant livraison)
          if (expiresAt != null &&
              _isActiveStatus(status) &&
              status != 'delivered')
            _buildExpirationTimer(expiresAt),

          // Timer de confirmation (après livraison)
          if (status == 'delivered' && confirmationDeadline != null)
            _buildConfirmationTimer(confirmationDeadline, deliveredAt),

          // Badge auto-confirmé
          if (autoConfirmedAt != null && status == 'completed')
            _buildAutoConfirmedBadge(),

          // Message de protection
          if (_isActiveStatus(status)) _buildProtectionMessage(status),

          const SizedBox(height: 16),

          // Boutons d'action
          _buildActionButtons(context, status),
        ],
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    final config = _getStatusConfig(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: config['color'].withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(config['icon'], size: 14, color: config['color']),
          const SizedBox(width: 4),
          Text(
            config['label'],
            style: TextStyle(
              color: config['color'],
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getStatusConfig(String status) {
    switch (status) {
      case 'pending':
        return {
          'label': 'En attente',
          'color': Colors.orange,
          'icon': Icons.hourglass_empty,
        };
      case 'confirmed':
        return {
          'label': 'Confirmé',
          'color': Colors.blue,
          'icon': Icons.check_circle_outline,
        };
      case 'preparing':
        return {
          'label': 'Préparation',
          'color': Colors.purple,
          'icon': Icons.inventory_2,
        };
      case 'shipped':
        return {
          'label': 'En livraison',
          'color': AppTheme.primaryColor,
          'icon': Icons.delivery_dining,
        };
      case 'ready_pickup':
        return {'label': 'Prêt', 'color': Colors.teal, 'icon': Icons.store};
      case 'arrived':
        return {
          'label': 'Client arrivé',
          'color': Colors.blue,
          'icon': Icons.person_pin_circle,
        };
      case 'delivered':
        return {
          'label': 'À confirmer',
          'color': Colors.green,
          'icon': Icons.done_all,
        };
      case 'completed':
        return {
          'label': 'Terminé',
          'color': Colors.green,
          'icon': Icons.verified,
        };
      case 'cancelled':
        return {'label': 'Annulé', 'color': Colors.red, 'icon': Icons.cancel};
      case 'expired':
        return {
          'label': 'Expiré',
          'color': Colors.grey,
          'icon': Icons.timer_off,
        };
      case 'refunded':
        return {
          'label': 'Remboursé',
          'color': Colors.blue,
          'icon': Icons.replay,
        };
      default:
        return {
          'label': status,
          'color': Colors.grey,
          'icon': Icons.help_outline,
        };
    }
  }

  Widget _buildTrackingTimeline(String currentStatus, String deliveryMode) {
    // Flux simplifié: paiement confirmé = commande directement en préparation
    // Pour pickup: préparation → prêt → client arrivé → terminé
    final steps = deliveryMode == 'pickup'
        ? ['preparing', 'ready_pickup', 'arrived', 'completed']
        : ['preparing', 'shipped', 'delivered', 'completed'];

    final labels = deliveryMode == 'pickup'
        ? ['Préparation', 'Prêt', 'Arrivé', 'Terminé']
        : ['Préparation', 'En livraison', 'Livré', 'Terminé'];

    final icons = deliveryMode == 'pickup'
        ? [
            Icons.inventory,
            Icons.store,
            Icons.person_pin_circle,
            Icons.verified,
          ]
        : [Icons.inventory, Icons.delivery_dining, Icons.home, Icons.verified];

    int currentIndex = steps.indexOf(currentStatus);
    if (currentIndex == -1) currentIndex = 0;

    // Cas spéciaux
    if (['cancelled', 'expired', 'refunded'].contains(currentStatus)) {
      return _buildCancelledTimeline(currentStatus);
    }

    return SizedBox(
      height: 80,
      child: Row(
        children: List.generate(steps.length, (index) {
          final isCompleted = index <= currentIndex;
          final isCurrent = index == currentIndex;

          return Expanded(
            child: Column(
              children: [
                // Ligne + Cercle
                Row(
                  children: [
                    // Ligne gauche
                    if (index > 0)
                      Expanded(
                        child: Container(
                          height: 3,
                          color: isCompleted
                              ? AppTheme.primaryColor
                              : Colors.grey[300],
                        ),
                      ),
                    // Cercle
                    Container(
                      width: isCurrent ? 36 : 28,
                      height: isCurrent ? 36 : 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isCompleted
                            ? AppTheme.primaryColor
                            : Colors.grey[300],
                        border: isCurrent
                            ? Border.all(color: AppTheme.primaryColor, width: 3)
                            : null,
                      ),
                      child: Icon(
                        icons[index],
                        size: isCurrent ? 18 : 14,
                        color: isCompleted ? Colors.white : Colors.grey,
                      ),
                    ),
                    // Ligne droite
                    if (index < steps.length - 1)
                      Expanded(
                        child: Container(
                          height: 3,
                          color: index < currentIndex
                              ? AppTheme.primaryColor
                              : Colors.grey[300],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                // Label
                Text(
                  labels[index],
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                    color: isCompleted ? AppTheme.primaryColor : Colors.grey,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildCancelledTimeline(String status) {
    final config = _getStatusConfig(status);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: config['color'].withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(config['icon'], color: config['color'], size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status == 'expired'
                      ? 'Commande expirée'
                      : status == 'refunded'
                      ? 'Commande remboursée'
                      : 'Commande annulée',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: config['color'],
                  ),
                ),
                Text(
                  status == 'expired'
                      ? 'Délai de livraison dépassé. Vous avez été remboursé.'
                      : 'Votre paiement a été remboursé.',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpirationTimer(DateTime expiresAt) {
    final remaining = expiresAt.difference(DateTime.now());
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;

    if (remaining.isNegative) {
      return const SizedBox.shrink();
    }

    final isUrgent = hours < 12;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isUrgent
            ? Colors.red.withValues(alpha: 0.1)
            : Colors.blue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isUrgent
              ? Colors.red.withValues(alpha: 0.3)
              : Colors.blue.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.timer,
            color: isUrgent ? Colors.red : Colors.blue,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Livraison attendue dans ${hours}h ${minutes}min',
              style: TextStyle(
                color: isUrgent ? Colors.red : Colors.blue,
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Timer de confirmation après livraison (72h)
  Widget _buildConfirmationTimer(DateTime deadline, DateTime? deliveredAt) {
    final remaining = deadline.difference(DateTime.now());
    final hours = remaining.inHours;
    final minutes = remaining.inMinutes % 60;

    if (remaining.isNegative) {
      return Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
        ),
        child: const Row(
          children: [
            Icon(Icons.auto_awesome, color: Colors.orange, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Confirmation automatique en cours...',
                style: TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isUrgent = hours < 24;

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isUrgent
            ? Colors.orange.withValues(alpha: 0.1)
            : Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isUrgent
              ? Colors.orange.withValues(alpha: 0.3)
              : Colors.green.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isUrgent ? Icons.timer : Icons.schedule,
                color: isUrgent ? Colors.orange : Colors.green,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isUrgent
                      ? '⚠️ Confirmez dans ${hours}h ${minutes}min'
                      : 'Confirmez dans ${hours}h ${minutes}min',
                  style: TextStyle(
                    color: isUrgent ? Colors.orange : Colors.green,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            isUrgent
                ? 'Après ce délai, la commande sera auto-confirmée et le paiement libéré.'
                : 'Vous avez jusqu\'à 72h pour signaler un problème.',
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  /// Badge pour les commandes auto-confirmées
  Widget _buildAutoConfirmedBadge() {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.auto_awesome, color: Colors.blue, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Confirmée automatiquement',
                  style: TextStyle(
                    color: Colors.blue,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                Text(
                  'Si problème, contestez dans les 7 jours.',
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProtectionMessage(String status) {
    String message;
    IconData icon;
    Color color;

    switch (status) {
      case 'pending':
      case 'confirmed':
      case 'preparing':
        message =
            '🔒 Votre paiement est sécurisé. Il ne sera libéré qu\'après confirmation de réception.';
        icon = Icons.security;
        color = Colors.green;
        break;
      case 'shipped':
      case 'ready_pickup':
        message =
            '📦 Votre commande arrive ! Confirmez la réception pour finaliser.';
        icon = Icons.local_shipping;
        color = AppTheme.primaryColor;
        break;
      case 'delivered':
        message =
            '✅ Confirmez la réception pour libérer le paiement au vendeur.';
        icon = Icons.verified_user;
        color = Colors.green;
        break;
      default:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 12, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context, String status) {
    final showContactButton =
        onContactVendor != null &&
        !['completed', 'cancelled', 'expired', 'refunded'].contains(status);

    return Row(
      children: [
        // Bouton contacter vendeur (visible sauf si terminé ou si pas de callback)
        if (showContactButton)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onContactVendor,
              icon: const Icon(Icons.chat, size: 18),
              label: const Text('Contacter'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),

        if (showContactButton) const SizedBox(width: 12),

        // Bouton principal selon le statut
        if (status == 'delivered')
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: onConfirmDelivery,
              icon: const Icon(Icons.check_circle, size: 18),
              label: const Text('Confirmer réception'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          )
        else if (['pending', 'confirmed'].contains(status))
          Expanded(
            child: TextButton.icon(
              onPressed: onCancelOrder,
              icon: const Icon(Icons.cancel, size: 18, color: Colors.red),
              label: const Text('Annuler', style: TextStyle(color: Colors.red)),
            ),
          ),
      ],
    );
  }

  bool _isActiveStatus(String status) {
    return !['completed', 'cancelled', 'expired', 'refunded'].contains(status);
  }
}
