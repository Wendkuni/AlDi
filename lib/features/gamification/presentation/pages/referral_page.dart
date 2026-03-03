import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/referral_service.dart';
import '../../domain/referral_model.dart';

class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key});

  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  ReferralCodeModel? _myCode;
  List<ReferralModel> _referrals = [];
  Map<String, dynamic> _stats = {};
  bool _isLoading = true;
  final _codeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    try {
      final code = await ReferralService.getMyReferralCode();
      final referrals = await ReferralService.getMyReferrals();
      final stats = await ReferralService.getReferralStats();
      
      if (mounted) {
        setState(() {
          _myCode = code;
          _referrals = referrals;
          _stats = stats;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _shareViaWhatsApp() async {
    if (_myCode == null) return;
    
    final message = ReferralService.generateShareMessage(_myCode!.code);
    final whatsappUrl = 'whatsapp://send?text=${Uri.encodeComponent(message)}';
    
    try {
      if (await canLaunchUrl(Uri.parse(whatsappUrl))) {
        await launchUrl(Uri.parse(whatsappUrl));
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('WhatsApp n\'est pas installé')),
          );
        }
      }
    } catch (e) {
      // Fallback to Share
      await Share.share(message);
    }
  }

  Future<void> _shareViaSMS() async {
    if (_myCode == null) return;
    
    final message = ReferralService.generateShareMessage(_myCode!.code);
    final smsUrl = 'sms:?body=${Uri.encodeComponent(message)}';
    
    try {
      if (await canLaunchUrl(Uri.parse(smsUrl))) {
        await launchUrl(Uri.parse(smsUrl));
      }
    } catch (e) {
      await Share.share(message);
    }
  }

  Future<void> _copyCode() async {
    if (_myCode == null) return;
    
    await Clipboard.setData(ClipboardData(text: _myCode!.code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check, color: Colors.white),
              SizedBox(width: 8),
              Text('Code copié !'),
            ],
          ),
          backgroundColor: AppTheme.statusSuccess,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _shareGeneric() async {
    if (_myCode == null) return;
    
    final message = ReferralService.generateShareMessage(_myCode!.code);
    await Share.share(message);
  }

  void _showApplyCodeDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Entrer un code parrain'),
        content: TextField(
          controller: _codeController,
          decoration: const InputDecoration(
            hintText: 'Ex: ABC123',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.card_giftcard),
          ),
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            UpperCaseTextFormatter(),
            LengthLimitingTextInputFormatter(10),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (_codeController.text.isEmpty) return;
              
              Navigator.pop(context);
              
              final result = await ReferralService.applyReferralCode(_codeController.text);
              
              if (mounted) {
                if (result['success']) {
                  _showSuccessDialog(result);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result['message']),
                      backgroundColor: AppTheme.statusError,
                    ),
                  );
                }
              }
              
              _codeController.clear();
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog(Map<String, dynamic> result) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppTheme.statusSuccess.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.celebration,
                  color: AppTheme.statusSuccess,
                  size: 50,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Félicitations !',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Code parrain appliqué avec succès !\nVous avez gagné ${result['reward_points']} points !',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.statusSuccess,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Super !'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text('Parrainage'),
        actions: [
          IconButton(
            icon: const Icon(Icons.input),
            tooltip: 'Entrer un code',
            onPressed: _showApplyCodeDialog,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Carte code parrain
                    _buildReferralCodeCard(),
                    
                    const SizedBox(height: 16),
                    
                    // Boutons de partage
                    _buildShareButtons(),
                    
                    const SizedBox(height: 20),
                    
                    // Statistiques
                    _buildStatsCard(),
                    
                    const SizedBox(height: 20),
                    
                    // Récompenses
                    _buildRewardsInfo(),
                    
                    const SizedBox(height: 20),
                    
                    // Liste des filleuls
                    _buildReferralsList(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildReferralCodeCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.tertiaryColor, AppTheme.primaryColor],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.tertiaryColor.withOpacity(0.3),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          const Icon(
            Icons.card_giftcard,
            color: Colors.white,
            size: 48,
          ),
          const SizedBox(height: 12),
          const Text(
            'Votre code parrain',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _copyCode,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _myCode?.code ?? '---',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 4,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.copy, color: Colors.white70, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Partagez ce code et gagnez des points !',
            style: TextStyle(
              color: Colors.white.withOpacity(0.8),
              fontSize: 12,
            ),
          ),
          if (_myCode?.expiresAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Expire le ${_formatDate(_myCode!.expiresAt!)}',
              style: TextStyle(
                color: Colors.white.withOpacity(0.6),
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildShareButtons() {
    return Row(
      children: [
        Expanded(
          child: _buildShareButton(
            icon: Icons.message,
            label: 'WhatsApp',
            color: Colors.green,
            onTap: _shareViaWhatsApp,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildShareButton(
            icon: Icons.sms,
            label: 'SMS',
            color: Colors.blue,
            onTap: _shareViaSMS,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildShareButton(
            icon: Icons.share,
            label: 'Partager',
            color: Colors.orange,
            onTap: _shareGeneric,
          ),
        ),
      ],
    );
  }

  Widget _buildShareButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w500,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            icon: Icons.people,
            value: '${_stats['total_referrals'] ?? 0}',
            label: 'Filleuls',
            color: Colors.purple,
          ),
          Container(
            width: 1,
            height: 50,
            color: Colors.grey[200],
          ),
          _buildStatItem(
            icon: Icons.check_circle,
            value: '${_stats['completed_referrals'] ?? 0}',
            label: 'Validés',
            color: Colors.green,
          ),
          Container(
            width: 1,
            height: 50,
            color: Colors.grey[200],
          ),
          _buildStatItem(
            icon: Icons.stars,
            value: '${_stats['total_points_earned'] ?? 0}',
            label: 'Points gagnés',
            color: Colors.amber,
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey[600],
          ),
        ),
      ],
    );
  }

  Widget _buildRewardsInfo() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.emoji_events, color: Colors.amber),
              SizedBox(width: 8),
              Text(
                'Récompenses',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildRewardRow(
            icon: Icons.person_add,
            title: 'Pour vous (parrain)',
            reward: '+200 pts',
            description: 'Quand votre filleul fait son premier achat',
          ),
          const Divider(height: 24),
          _buildRewardRow(
            icon: Icons.card_giftcard,
            title: 'Pour votre filleul',
            reward: '+100 pts',
            description: 'À l\'inscription avec votre code',
          ),
          const Divider(height: 24),
          _buildRewardRow(
            icon: Icons.trending_up,
            title: 'Bonus niveaux',
            reward: '+500 pts',
            description: 'À chaque 5 filleuls validés',
          ),
        ],
      ),
    );
  }

  Widget _buildRewardRow({
    required IconData icon,
    required String title,
    required String reward,
    required String description,
  }) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.amber[100],
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.amber[700], size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                description,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.green[100],
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            reward,
            style: TextStyle(
              color: Colors.green[700],
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReferralsList() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.people, color: Colors.purple),
              SizedBox(width: 8),
              Text(
                'Mes filleuls',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_referrals.isEmpty)
            Center(
              child: Column(
                children: [
                  Icon(Icons.people_outline, size: 48, color: Colors.grey[400]),
                  const SizedBox(height: 8),
                  Text(
                    'Pas encore de filleul',
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Partagez votre code pour commencer !',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[400],
                    ),
                  ),
                ],
              ),
            )
          else
            ...(_referrals.map((r) => _buildReferralItem(r))),
        ],
      ),
    );
  }

  Widget _buildReferralItem(ReferralModel referral) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: Colors.purple[100],
            child: Text(
              (referral.refereeName)[0].toUpperCase(),
              style: TextStyle(
                color: Colors.purple[700],
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  referral.refereeName,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  'Inscrit le ${_formatDate(referral.createdAt)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _getStatusColor(referral.status).withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              referral.statusLabel,
              style: TextStyle(
                fontSize: 11,
                color: _getStatusColor(referral.status),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'completed':
        return Colors.green;
      case 'rewarded':
        return Colors.purple;
      case 'expired':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }
}

// Helper pour formater le code en majuscules
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}
