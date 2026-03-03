import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/push_notification_service.dart';

class DeliveryPendingScreen extends StatefulWidget {
  const DeliveryPendingScreen({super.key});

  @override
  State<DeliveryPendingScreen> createState() => _DeliveryPendingScreenState();
}

class _DeliveryPendingScreenState extends State<DeliveryPendingScreen> {
  final _supabase = Supabase.instance.client;
  String _status = 'pending';

  @override
  void initState() {
    super.initState();
    _checkStatus();
    _setupRealtimeListener();
  }

  Future<void> _checkStatus() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final response = await _supabase
          .from('delivery_persons')
          .select('status')
          .eq('user_id', user.id)
          .maybeSingle();

      if (response != null) {
        setState(() => _status = response['status']);
        
        if (_status == 'active') {
          context.go('/delivery/dashboard');
        }
      }
    } catch (e) {
      debugPrint('Error checking status: $e');
    }
  }

  void _setupRealtimeListener() {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    _supabase
        .channel('delivery_status')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'delivery_persons',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: user.id,
          ),
          callback: (payload) {
            final newStatus = payload.newRecord['status'];
            if (newStatus == 'active' && mounted) {
              context.go('/delivery/dashboard');
            }
          },
        )
        .subscribe();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icône
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: _status == 'pending' 
                      ? Colors.orange.withValues(alpha: 0.1)
                      : _status == 'suspended'
                          ? Colors.red.withValues(alpha: 0.1)
                          : Colors.green.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _status == 'pending'
                      ? Icons.hourglass_top
                      : _status == 'suspended'
                          ? Icons.block
                          : Icons.check_circle,
                  size: 60,
                  color: _status == 'pending'
                      ? Colors.orange
                      : _status == 'suspended'
                          ? Colors.red
                          : Colors.green,
                ),
              ),
              
              const SizedBox(height: 32),
              
              // Titre
              Text(
                _status == 'pending'
                    ? 'Vérification en cours'
                    : _status == 'suspended'
                        ? 'Compte suspendu'
                        : 'Compte activé!',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 16),
              
              // Description
              Text(
                _status == 'pending'
                    ? 'Votre profil livreur est en cours de vérification par notre équipe. '
                      'Vous recevrez une notification une fois approuvé.'
                    : _status == 'suspended'
                        ? 'Votre compte a été suspendu. Contactez le support pour plus d\'informations.'
                        : 'Félicitations! Vous pouvez maintenant accepter des livraisons.',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
              
              const SizedBox(height: 32),
              
              // Timeline de vérification
              if (_status == 'pending')
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _buildStep(
                        'Profil soumis',
                        'Vos informations ont été enregistrées',
                        true,
                      ),
                      _buildStepDivider(),
                      _buildStep(
                        'Vérification',
                        'Notre équipe examine votre profil',
                        false,
                        isInProgress: true,
                      ),
                      _buildStepDivider(),
                      _buildStep(
                        'Activation',
                        'Vous pourrez commencer à livrer',
                        false,
                      ),
                    ],
                  ),
                ),
              
              const SizedBox(height: 32),
              
              // Estimation
              if (_status == 'pending')
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.timer, color: Colors.blue[700]),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Délai estimé: 24-48 heures',
                          style: TextStyle(color: Colors.blue),
                        ),
                      ),
                    ],
                  ),
                ),
              
              const Spacer(),
              
              // Bouton pour continuer comme client
              TextButton(
                onPressed: () => context.go('/home'),
                child: const Text('Continuer comme acheteur'),
              ),
              
              const SizedBox(height: 8),
              
              // Bouton de déconnexion
              TextButton.icon(
                onPressed: () async {
                  // Arrêter les vérifications actives mais garder les notifications
                  PushNotificationService().stopActiveChecks();
                  await _supabase.auth.signOut();
                  if (context.mounted) {
                    context.go('/login');
                  }
                },
                icon: const Icon(Icons.logout, size: 18),
                label: const Text('Se déconnecter'),
                style: TextButton.styleFrom(foregroundColor: Colors.grey),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(String title, String subtitle, bool isCompleted, {bool isInProgress = false}) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isCompleted 
                ? Colors.green 
                : isInProgress 
                    ? Colors.orange 
                    : Colors.grey[300],
          ),
          child: Icon(
            isCompleted 
                ? Icons.check 
                : isInProgress 
                    ? Icons.more_horiz 
                    : Icons.circle,
            size: 18,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: isCompleted || isInProgress ? Colors.black : Colors.grey,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStepDivider() {
    return Container(
      margin: const EdgeInsets.only(left: 15),
      height: 24,
      width: 2,
      color: Colors.grey[300],
    );
  }
}
