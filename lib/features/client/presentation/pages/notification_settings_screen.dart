import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/notification_preferences_service.dart';

/// Page des paramètres de notifications
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  final _prefsService = NotificationPreferencesService();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    await _prefsService.loadPreferences();
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Info card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          color: Colors.blue,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Personnalisez les notifications que vous souhaitez recevoir.',
                            style: TextStyle(
                              color: Colors.blue[700],
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Section Achats
                  _buildSectionTitle('Achats & Commandes', Icons.shopping_bag),
                  const SizedBox(height: 12),
                  _buildNotificationSwitch(
                    title: 'Nouveaux produits',
                    subtitle: 'Recevez des alertes quand de nouveaux produits sont ajoutés',
                    icon: Icons.new_releases,
                    value: _prefsService.newProduct,
                    onChanged: (value) async {
                      await _prefsService.setNewProduct(value);
                      setState(() {});
                    },
                  ),
                  _buildNotificationSwitch(
                    title: 'Mises à jour de commandes',
                    subtitle: 'Suivez l\'évolution de vos commandes en temps réel',
                    icon: Icons.local_shipping,
                    value: _prefsService.orderUpdate,
                    onChanged: (value) async {
                      await _prefsService.setOrderUpdate(value);
                      setState(() {});
                    },
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Section Livraison
                  _buildSectionTitle('Livraison', Icons.delivery_dining),
                  const SizedBox(height: 12),
                  _buildNotificationSwitch(
                    title: 'Livreur arrivé',
                    subtitle: 'Soyez alerté quand le livreur arrive pour vous livrer',
                    icon: Icons.person_pin_circle,
                    value: _prefsService.deliveryArrived,
                    onChanged: (value) async {
                      await _prefsService.setDeliveryArrived(value);
                      setState(() {});
                    },
                  ),
                  _buildNotificationSwitch(
                    title: 'Client arrivé (vendeurs)',
                    subtitle: 'Soyez alerté quand un client vient retirer sa commande',
                    icon: Icons.storefront,
                    value: _prefsService.clientArrived,
                    onChanged: (value) async {
                      await _prefsService.setClientArrived(value);
                      setState(() {});
                    },
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Section Lives & Promos
                  _buildSectionTitle('Lives & Promotions', Icons.live_tv),
                  const SizedBox(height: 12),
                  _buildNotificationSwitch(
                    title: 'Lives en cours',
                    subtitle: 'Ne manquez aucun live de vos boutiques préférées',
                    icon: Icons.videocam,
                    value: _prefsService.liveStream,
                    onChanged: (value) async {
                      await _prefsService.setLiveStream(value);
                      setState(() {});
                    },
                  ),
                  _buildNotificationSwitch(
                    title: 'Ventes flash',
                    subtitle: 'Recevez des alertes pour les promotions exceptionnelles',
                    icon: Icons.flash_on,
                    value: _prefsService.flashSale,
                    onChanged: (value) async {
                      await _prefsService.setFlashSale(value);
                      setState(() {});
                    },
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Actions rapides
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _disableAll,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Tout désactiver'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _enableAll,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Tout activer'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: AppTheme.primaryColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationSwitch({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: value 
                ? AppTheme.primaryColor.withOpacity(0.1)
                : Colors.grey.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: value ? AppTheme.primaryColor : Colors.grey,
            size: 20,
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 15,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey[600],
          ),
        ),
        trailing: Switch(
          value: value,
          onChanged: onChanged,
          activeColor: AppTheme.primaryColor,
        ),
      ),
    );
  }

  Future<void> _enableAll() async {
    await _prefsService.setNewProduct(true);
    await _prefsService.setOrderUpdate(true);
    await _prefsService.setDeliveryArrived(true);
    await _prefsService.setClientArrived(true);
    await _prefsService.setLiveStream(true);
    await _prefsService.setFlashSale(true);
    setState(() {});
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Toutes les notifications activées'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _disableAll() async {
    await _prefsService.setNewProduct(false);
    await _prefsService.setOrderUpdate(false);
    await _prefsService.setDeliveryArrived(false);
    await _prefsService.setClientArrived(false);
    await _prefsService.setLiveStream(false);
    await _prefsService.setFlashSale(false);
    setState(() {});
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Toutes les notifications désactivées'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }
}
