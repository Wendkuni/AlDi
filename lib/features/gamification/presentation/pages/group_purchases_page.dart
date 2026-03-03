import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:async';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/group_purchase_service.dart';
import '../../domain/group_purchase_model.dart';

class GroupPurchasesPage extends StatefulWidget {
  const GroupPurchasesPage({super.key});

  @override
  State<GroupPurchasesPage> createState() => _GroupPurchasesPageState();
}

class _GroupPurchasesPageState extends State<GroupPurchasesPage>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;
  List<GroupPurchaseModel> _openGroups = [];
  List<GroupPurchaseModel> _myGroups = [];
  List<Map<String, dynamic>> _groupProducts =
      []; // Produits avec achat groupé activé
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    try {
      // Charger les produits avec achat groupé activé
      final productsResponse = await _supabase
          .from('products')
          .select('*, shop:shops(id, name, vendor_id)')
          .eq('group_purchase_enabled', true)
          .eq('is_available', true)
          .order('created_at', ascending: false);

      final open = await GroupPurchaseService.getOpenGroupPurchases();
      final my = await GroupPurchaseService.getUserGroupPurchases();

      if (mounted) {
        setState(() {
          _groupProducts = List<Map<String, dynamic>>.from(productsResponse);
          _openGroups = open;
          _myGroups = my;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Ancien nom pour compatibilité
  Future<void> _loadGroupPurchases() => _loadData();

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
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.group, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 8),
            const Text('Achats Groupés'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _showJoinByCodeDialog,
            tooltip: 'Rejoindre avec un code',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.inventory_2, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    'Produits (${_groupProducts.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.groups, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    'Groupes (${_openGroups.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.person, size: 16),
                  const SizedBox(width: 4),
                  Text(
                    'Mes (${_myGroups.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildProductsGrid(),
                  _buildGroupList(_openGroups, showJoinButton: true),
                  _buildGroupList(_myGroups, showJoinButton: false),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateGroupDialog(),
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add),
        label: const Text('Créer un groupe'),
      ),
    );
  }

  void _showCreateGroupDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.group_add, size: 48, color: Colors.blue),
            ),
            const SizedBox(height: 16),
            const Text(
              'Créer un Achat Groupé',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Pour créer un achat groupé, rendez-vous sur la page d\'un produit et cliquez sur le bouton groupe (icône bleue).',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[600], fontSize: 14),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Fermer'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/products');
                    },
                    icon: const Icon(Icons.shopping_bag),
                    label: const Text('Voir produits'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ========== GRILLE DES PRODUITS AVEC ACHAT GROUPÉ ==========
  Widget _buildProductsGrid() {
    if (_groupProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              'Aucun produit avec achat groupé',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              'Revenez plus tard !',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.65,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _groupProducts.length,
      itemBuilder: (context, index) {
        return _buildProductCard(_groupProducts[index]);
      },
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final images = _parseImageUrls(product['image_urls']);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final shop = product['shop'];
    final shopName = shop?['name'] ?? 'Boutique';
    final productName = product['name']?.toString() ?? 'Produit';
    final price = product['price']?.toString() ?? '0';

    // Réductions configurées par le vendeur
    final discount2 = product['group_discount_2'] as int?;
    final discount5 = product['group_discount_5'] as int?;
    final discount10 = product['group_discount_10'] as int?;

    // Meilleure réduction disponible
    int? bestDiscount;
    if (discount10 != null)
      bestDiscount = discount10;
    else if (discount5 != null)
      bestDiscount = discount5;
    else if (discount2 != null)
      bestDiscount = discount2;

    return GestureDetector(
      onTap: () => context.push('/product/${product['id']}'),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image avec badge
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(12),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: imageUrl != null
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                color: Colors.grey[100],
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Container(
                                color: Colors.grey[100],
                                child: Icon(
                                  Icons.image_not_supported,
                                  color: Colors.grey[400],
                                ),
                              ),
                            )
                          : Container(
                              color: Colors.grey[100],
                              child: Icon(
                                Icons.inventory_2_outlined,
                                size: 40,
                                color: Colors.grey[400],
                              ),
                            ),
                    ),
                  ),
                  // Badge achat groupé
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.blue[600]!, Colors.blue[400]!],
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.groups,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            bestDiscount != null ? '-$bestDiscount%' : 'Groupe',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Infos
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      shopName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                    ),
                    const Spacer(),
                    // Prix et réductions
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$price F CFA',
                            style: TextStyle(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Afficher les paliers de réduction
                    if (discount2 != null ||
                        discount5 != null ||
                        discount10 != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 4,
                          children: [
                            if (discount2 != null)
                              _buildDiscountChip('2+', discount2),
                            if (discount5 != null)
                              _buildDiscountChip('5+', discount5),
                            if (discount10 != null)
                              _buildDiscountChip('10+', discount10),
                          ],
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

  Widget _buildDiscountChip(String label, int discount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Text(
        '$label: -$discount%',
        style: TextStyle(
          fontSize: 8,
          color: Colors.green[700],
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  List<String> _parseImageUrls(dynamic rawImages) {
    if (rawImages == null) return [];

    if (rawImages is List) {
      return rawImages
          .map((e) => e?.toString() ?? '')
          .where((url) => url.isNotEmpty && url.startsWith('http'))
          .toList();
    }

    if (rawImages is String && rawImages.isNotEmpty) {
      if (rawImages.startsWith('[') && rawImages.endsWith(']')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', '').replaceAll("'", ''))
            .where((url) => url.isNotEmpty && url.startsWith('http'))
            .toList();
      }
      if (rawImages.startsWith('http')) {
        return [rawImages];
      }
    }
    return [];
  }

  Widget _buildGroupList(
    List<GroupPurchaseModel> groups, {
    required bool showJoinButton,
  }) {
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.group_off, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text(
              showJoinButton
                  ? 'Aucun achat groupé disponible'
                  : 'Vous n\'avez rejoint aucun groupe',
              style: TextStyle(fontSize: 18, color: Colors.grey[600]),
            ),
            const SizedBox(height: 8),
            Text(
              showJoinButton
                  ? 'Créez le premier ou rejoignez avec un code !'
                  : 'Explorez les groupes disponibles',
              style: TextStyle(fontSize: 14, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: GroupPurchaseCard(
            groupPurchase: groups[index],
            showJoinButton: showJoinButton,
            onJoin: () => _joinGroup(groups[index]),
            onShare: () => _shareGroup(groups[index]),
            onTap: () => _showGroupDetails(groups[index]),
          ),
        );
      },
    );
  }

  void _showJoinByCodeDialog() {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rejoindre un groupe'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Entrez le code de partage pour rejoindre un achat groupé',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Code de partage',
                hintText: 'Ex: ABCD1234',
                prefixIcon: Icon(Icons.vpn_key),
                border: OutlineInputBorder(),
              ),
              textCapitalization: TextCapitalization.characters,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _joinByCode(controller.text);
            },
            child: const Text('Rejoindre'),
          ),
        ],
      ),
    );
  }

  Future<void> _joinByCode(String code) async {
    if (code.isEmpty) return;

    final group = await GroupPurchaseService.getGroupPurchaseByCode(code);
    if (group == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Code invalide ou groupe non trouvé'),
            backgroundColor: AppTheme.statusError,
          ),
        );
      }
      return;
    }

    await _joinGroup(group);
  }

  Future<void> _joinGroup(GroupPurchaseModel group) async {
    final result = await GroupPurchaseService.joinGroupPurchase(group.id);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message']),
          backgroundColor: result['success']
              ? AppTheme.statusSuccess
              : AppTheme.statusError,
        ),
      );

      if (result['success']) {
        _loadGroupPurchases();
      }
    }
  }

  void _shareGroup(GroupPurchaseModel group) async {
    final message = GroupPurchaseService.generateWhatsAppMessage(group);

    // Essayer WhatsApp d'abord
    final whatsappUrl = 'https://wa.me/?text=${Uri.encodeComponent(message)}';
    if (await canLaunchUrl(Uri.parse(whatsappUrl))) {
      await launchUrl(
        Uri.parse(whatsappUrl),
        mode: LaunchMode.externalApplication,
      );
    } else {
      // Fallback vers le partage système
      await Share.share(message);
    }
  }

  void _showGroupDetails(GroupPurchaseModel group) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => GroupPurchaseDetailSheet(
        groupPurchase: group,
        onJoin: () => _joinGroup(group),
        onShare: () => _shareGroup(group),
        onFinalized: _loadGroupPurchases,
      ),
    );
  }
}

class GroupPurchaseCard extends StatefulWidget {
  final GroupPurchaseModel groupPurchase;
  final bool showJoinButton;
  final VoidCallback? onJoin;
  final VoidCallback? onShare;
  final VoidCallback? onTap;

  const GroupPurchaseCard({
    super.key,
    required this.groupPurchase,
    this.showJoinButton = true,
    this.onJoin,
    this.onShare,
    this.onTap,
  });

  @override
  State<GroupPurchaseCard> createState() => _GroupPurchaseCardState();
}

class _GroupPurchaseCardState extends State<GroupPurchaseCard> {
  Timer? _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateRemaining(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateRemaining() {
    if (mounted) {
      setState(() {
        _remaining = widget.groupPurchase.timeRemaining;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.groupPurchase;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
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
          children: [
            // Header avec image et badge
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16),
                  ),
                  child: group.productImage != null
                      ? Image.network(
                          group.productImage!,
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _buildPlaceholder(),
                        )
                      : _buildPlaceholder(),
                ),

                // Badge économie
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.group, color: Colors.white, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          '-${group.savingsPercentage.toInt()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Countdown
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer, color: Colors.white, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          _formatDuration(_remaining),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Titre
                  Text(
                    group.title ?? group.productName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),

                  const SizedBox(height: 12),

                  // Prix
                  Row(
                    children: [
                      Text(
                        '${group.currentPrice.toInt()} FCFA',
                        style: const TextStyle(
                          color: AppTheme.primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${group.originalPrice.toInt()} FCFA',
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          color: Colors.grey,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Participants
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        // Avatars des participants
                        SizedBox(
                          width: 60,
                          height: 30,
                          child: Stack(
                            children: List.generate(
                              group.currentParticipants > 3
                                  ? 3
                                  : group.currentParticipants,
                              (index) => Positioned(
                                left: index * 15.0,
                                child: CircleAvatar(
                                  radius: 15,
                                  backgroundColor: index == 0
                                      ? AppTheme.primaryColor
                                      : (index == 1
                                            ? AppTheme.secondaryColor
                                            : AppTheme.accentColor),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${group.currentParticipants}/${group.minParticipants} participants',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              if (group.participantsNeeded > 0)
                                Text(
                                  'Plus que ${group.participantsNeeded} pour valider !',
                                  style: TextStyle(
                                    color: AppTheme.primaryDark,
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (group.hasReachedMinimum)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.statusSuccess,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'VALIDÉ',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 10,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Prochain palier de prix
                  if (group.nextPriceTarget != null &&
                      group.participantsForNextPrice != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '📉 ${group.participantsForNextPrice} personnes = ${group.nextPriceTarget!.toInt()} FCFA',
                        style: TextStyle(color: Colors.grey[600], fontSize: 12),
                      ),
                    ),

                  const SizedBox(height: 12),

                  // Boutons
                  Row(
                    children: [
                      if (widget.showJoinButton && group.canJoin)
                        Expanded(
                          child: ElevatedButton(
                            onPressed: widget.onJoin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: const Text(
                              'REJOINDRE',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      if (widget.showJoinButton && group.canJoin)
                        const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.onShare,
                          icon: const Icon(Icons.share, size: 18),
                          label: const Text('Partager'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.primaryColor,
                            side: const BorderSide(
                              color: AppTheme.primaryColor,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      height: 150,
      width: double.infinity,
      color: Colors.grey[200],
      child: Icon(Icons.image, size: 60, color: Colors.grey[400]),
    );
  }

  String _formatDuration(Duration duration) {
    if (duration.inDays > 0) {
      return '${duration.inDays}j ${duration.inHours % 24}h';
    } else if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}m';
    } else {
      return '${duration.inMinutes}m ${duration.inSeconds % 60}s';
    }
  }
}

class GroupPurchaseDetailSheet extends StatefulWidget {
  final GroupPurchaseModel groupPurchase;
  final VoidCallback? onJoin;
  final VoidCallback? onShare;
  final VoidCallback? onFinalized;

  const GroupPurchaseDetailSheet({
    super.key,
    required this.groupPurchase,
    this.onJoin,
    this.onShare,
    this.onFinalized,
  });

  @override
  State<GroupPurchaseDetailSheet> createState() =>
      _GroupPurchaseDetailSheetState();
}

class _GroupPurchaseDetailSheetState extends State<GroupPurchaseDetailSheet> {
  bool _isLoading = false;
  Map<String, dynamic>? _canFinalizeResult;

  @override
  void initState() {
    super.initState();
    _checkCanFinalize();
  }

  Future<void> _checkCanFinalize() async {
    if (widget.groupPurchase.isReadyToFinalize) {
      final result = await GroupPurchaseService.canFinalizeGroupPurchase(
        widget.groupPurchase.id,
      );
      if (mounted) {
        setState(() => _canFinalizeResult = result);
      }
    }
  }

  Future<void> _finalizeMyPurchase() async {
    setState(() => _isLoading = true);

    final result = await GroupPurchaseService.finalizeParticipantPurchase(
      widget.groupPurchase.id,
    );

    setState(() => _isLoading = false);

    if (mounted) {
      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ${result['message']} - Commande #${result['order_number']}',
            ),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'Voir',
              textColor: Colors.white,
              onPressed: () {
                Navigator.pop(context);
                // Naviguer vers les commandes
                GoRouter.of(context).push('/orders');
              },
            ),
          ),
        );
        widget.onFinalized?.call();
        Navigator.pop(context);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ ${result['error']}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  GroupPurchaseModel get groupPurchase => widget.groupPurchase;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),

            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [
                  // Code de partage
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.orange[50],
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange[200]!),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.qr_code,
                          color: Colors.orange,
                          size: 32,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Code de partage',
                                style: TextStyle(color: Colors.grey),
                              ),
                              Text(
                                groupPurchase.shareCode,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: groupPurchase.shareCode),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Code copié !')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Image produit
                  if (groupPurchase.productImage != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        groupPurchase.productImage!,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),

                  const SizedBox(height: 16),

                  // Nom du produit
                  Text(
                    groupPurchase.productName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Tableau des prix par palier
                  _buildPriceTiers(),

                  const SizedBox(height: 20),

                  // Statut du groupe
                  _buildGroupStatusBanner(),

                  const SizedBox(height: 20),

                  // Liste des participants
                  const Text(
                    'Participants',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildParticipantsList(),
                ],
              ),
            ),

            // Boutons en bas - selon le statut du groupe
            _buildBottomButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupStatusBanner() {
    Color bgColor;
    Color textColor;
    IconData icon;
    String message;
    Widget? extraWidget;

    if (groupPurchase.isPaymentPending) {
      // En attente de paiement
      bgColor = Colors.orange[50]!;
      textColor = Colors.orange[700]!;
      icon = Icons.payment;
      final remaining = groupPurchase.remainingAmount;
      final progress = (groupPurchase.paymentProgress * 100).toInt();
      message = 'En attente de paiement ($progress% payé)';
      extraWidget = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: groupPurchase.paymentProgress,
            backgroundColor: Colors.orange[100],
            valueColor: AlwaysStoppedAnimation(Colors.orange[700]),
          ),
          const SizedBox(height: 4),
          Text(
            'Reste à payer: ${remaining.toInt()} FCFA',
            style: TextStyle(fontSize: 12, color: Colors.orange[600]),
          ),
        ],
      );
    } else if (groupPurchase.isPaid || groupPurchase.isProcessing) {
      bgColor = Colors.green[50]!;
      textColor = Colors.green[700]!;
      icon = Icons.check_circle;
      message = 'Paiement complet ! Commandes en préparation.';
    } else if (groupPurchase.isReadyToFinalize) {
      bgColor = Colors.green[50]!;
      textColor = Colors.green[700]!;
      icon = Icons.check_circle;
      message = 'Groupe accepté ! Paiements en cours d\'initialisation...';
    } else if (groupPurchase.isPending) {
      bgColor = Colors.orange[50]!;
      textColor = Colors.orange[700]!;
      icon = Icons.hourglass_top;
      message = 'En attente d\'acceptation par le vendeur...';
    } else if (groupPurchase.isCompleted) {
      bgColor = Colors.blue[50]!;
      textColor = Colors.blue[700]!;
      icon = Icons.celebration;
      message = 'Achat groupé terminé avec succès !';
    } else if (groupPurchase.isOpen) {
      final needed = groupPurchase.participantsNeeded;
      bgColor = Colors.blue[50]!;
      textColor = Colors.blue[700]!;
      icon = Icons.group_add;
      message = needed > 0
          ? 'Encore $needed participant(s) nécessaire(s)'
          : 'Minimum atteint ! En attente d\'acceptation...';
    } else if (groupPurchase.isFailed || groupPurchase.isExpired) {
      bgColor = Colors.red[50]!;
      textColor = Colors.red[700]!;
      icon = Icons.error;
      message = groupPurchase.isExpired ? 'Groupe expiré' : 'Groupe échoué';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: textColor),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          if (extraWidget != null) extraWidget,
        ],
      ),
    );
  }

  Widget _buildBottomButtons() {
    // Si le groupe est en attente de paiement
    if (groupPurchase.isPaymentPending) {
      return _buildPaymentButton();
    }

    // Si le groupe est prêt à finaliser ET l'utilisateur peut finaliser
    if (groupPurchase.isReadyToFinalize &&
        _canFinalizeResult != null &&
        _canFinalizeResult!['canFinalize'] == true) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Prix à payer:'),
                    Text(
                      '${groupPurchase.currentPrice.toInt()} FCFA',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green[700],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Les paiements seront initialisés par le vendeur',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
      );
    }

    // Si le groupe a déjà une commande en cours pour cet utilisateur
    if (_canFinalizeResult != null && _canFinalizeResult!['order_id'] != null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              GoRouter.of(context).push('/orders');
            },
            icon: const Icon(Icons.receipt_long),
            label: const Text('VOIR MA COMMANDE'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              minimumSize: const Size(double.infinity, 50),
            ),
          ),
        ),
      );
    }

    // Si le groupe peut être rejoint
    if (groupPurchase.canJoin) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onShare,
                  icon: const Icon(Icons.share),
                  label: const Text('Partager'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.orange,
                    side: const BorderSide(color: Colors.orange),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onJoin?.call();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text(
                    'REJOINDRE LE GROUPE',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Sinon, juste le bouton partager
    if (!groupPurchase.isCompleted && !groupPurchase.isFailed) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: OutlinedButton.icon(
            onPressed: widget.onShare,
            icon: const Icon(Icons.share),
            label: const Text('Partager ce groupe'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.orange,
              side: const BorderSide(color: Colors.orange),
              padding: const EdgeInsets.symmetric(vertical: 16),
              minimumSize: const Size(double.infinity, 50),
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  /// Bouton de paiement mobile pour les achats groupés
  Widget _buildPaymentButton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Résumé des montants
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Votre part:'),
                      Text(
                        '${groupPurchase.currentPrice.toInt()} FCFA',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const Divider(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total groupe:'),
                      Text(
                        '${(groupPurchase.totalAmount ?? 0).toInt()} FCFA',
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Déjà payé:'),
                      Text(
                        '${(groupPurchase.paidAmount ?? 0).toInt()} FCFA',
                        style: TextStyle(color: Colors.green[600]),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Reste:',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${groupPurchase.remainingAmount.toInt()} FCFA',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange[700],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Options de paiement
            Row(
              children: [
                Expanded(
                  child: _buildPaymentMethodButton(
                    'Wave',
                    'assets/icons/wave.png',
                    Colors.blue,
                    () => _showPaymentDialog('wave'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildPaymentMethodButton(
                    'Orange Money',
                    'assets/icons/om.png',
                    Colors.orange,
                    () => _showPaymentDialog('orange_money'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Option payer pour tout le monde
            if (groupPurchase.remainingAmount > groupPurchase.currentPrice)
              TextButton.icon(
                onPressed: () => _showPayForAllDialog(),
                icon: const Icon(Icons.group, size: 18),
                label: Text(
                  'Payer pour tout le monde (${groupPurchase.remainingAmount.toInt()} FCFA)',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentMethodButton(
    String name,
    String iconPath,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.phone_android, color: color, size: 20),
            const SizedBox(width: 8),
            Text(
              name,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showPaymentDialog(String method) {
    // Naviguer vers la page de paiement dédiée
    Navigator.pop(context);
    GoRouter.of(context).push('/group-purchase-payment/${groupPurchase.id}');
  }

  void _showPayForAllDialog() {
    // Naviguer vers la page de paiement dédiée
    Navigator.pop(context);
    GoRouter.of(context).push('/group-purchase-payment/${groupPurchase.id}');
  }

  Widget _buildPriceTiers() {
    final tiers = <Map<String, dynamic>>[];

    tiers.add({
      'participants': 2,
      'price': groupPurchase.groupPrice2,
      'active': groupPurchase.currentParticipants >= 2,
    });

    if (groupPurchase.groupPrice3 != null) {
      tiers.add({
        'participants': 3,
        'price': groupPurchase.groupPrice3,
        'active': groupPurchase.currentParticipants >= 3,
      });
    }

    if (groupPurchase.groupPrice5 != null) {
      tiers.add({
        'participants': 5,
        'price': groupPurchase.groupPrice5,
        'active': groupPurchase.currentParticipants >= 5,
      });
    }

    if (groupPurchase.groupPrice10 != null) {
      tiers.add({
        'participants': 10,
        'price': groupPurchase.groupPrice10,
        'active': groupPurchase.currentParticipants >= 10,
      });
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey[300]!),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Participants',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Prix',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Économie',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          ...tiers.map((tier) {
            final savings =
                groupPurchase.originalPrice - (tier['price'] as double);
            final savingsPercent = (savings / groupPurchase.originalPrice * 100)
                .toInt();

            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tier['active'] ? Colors.orange[50] : null,
                border: Border(top: BorderSide(color: Colors.grey[300]!)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Icon(
                          Icons.group,
                          size: 16,
                          color: tier['active'] ? Colors.orange : Colors.grey,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${tier['participants']} pers.',
                          style: TextStyle(
                            fontWeight: tier['active']
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '${(tier['price'] as double).toInt()} FCFA',
                      style: TextStyle(
                        fontWeight: tier['active']
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: tier['active'] ? Colors.orange : null,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '-$savingsPercent%',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: tier['active']
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildParticipantsList() {
    final participants = groupPurchase.participants ?? [];

    if (participants.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text('Aucun participant pour le moment'),
      );
    }

    return Column(
      children: participants
          .map(
            (p) => ListTile(
              leading: CircleAvatar(
                backgroundImage: p.userAvatar != null
                    ? NetworkImage(p.userAvatar!)
                    : null,
                child: p.userAvatar == null ? const Icon(Icons.person) : null,
              ),
              title: Text(p.userName),
              subtitle: Text(
                'Rejoint le ${_formatDate(p.joinedAt)}',
                style: const TextStyle(fontSize: 12),
              ),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: p.paymentStatus == 'paid'
                      ? Colors.green[100]
                      : Colors.orange[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  p.paymentStatus == 'paid' ? 'Payé' : 'En attente',
                  style: TextStyle(
                    fontSize: 12,
                    color: p.paymentStatus == 'paid'
                        ? Colors.green[700]
                        : Colors.orange[700],
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}
