import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/theme/app_theme.dart';

/// Écran de notation du livreur après livraison
/// Style inspiré de Bolt Food
class RateDeliveryScreen extends StatefulWidget {
  final String orderId;
  final String deliveryPersonId;
  final String? deliveryPersonName;
  final String? deliveryPersonPhoto;

  const RateDeliveryScreen({
    super.key,
    required this.orderId,
    required this.deliveryPersonId,
    this.deliveryPersonName,
    this.deliveryPersonPhoto,
  });

  @override
  State<RateDeliveryScreen> createState() => _RateDeliveryScreenState();
}

class _RateDeliveryScreenState extends State<RateDeliveryScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _commentController = TextEditingController();

  int _rating = 0;
  bool _isSubmitting = false;
  bool _isSubmitted = false;

  // Tags prédéfinis pour les avis positifs et négatifs
  final List<String> _positiveTags = [
    'Rapide 🚀',
    'Poli 😊',
    'Soigneux 📦',
    'Ponctuel ⏰',
    'Communication 💬',
  ];

  final List<String> _negativeTags = [
    'Retard ⏳',
    'Impoli 😤',
    'Colis abîmé 📦',
    'Difficile à joindre 📵',
  ];

  final Set<String> _selectedTags = {};

  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _submitRating() async {
    if (_rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez donner une note'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      // Insérer l'avis
      await _supabase.from('delivery_reviews').insert({
        'order_id': widget.orderId,
        'delivery_person_id': widget.deliveryPersonId,
        'customer_id': userId,
        'rating': _rating,
        'comment': _commentController.text.isNotEmpty
            ? _commentController.text
            : null,
        'tags': _selectedTags.toList(),
        'created_at': DateTime.now().toIso8601String(),
      });

      // Mettre à jour la note moyenne du livreur
      await _updateDeliveryPersonRating();

      setState(() {
        _isSubmitted = true;
        _isSubmitting = false;
      });

      // Fermer après 2 secondes
      await Future.delayed(const Duration(seconds: 2));
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      debugPrint('Erreur soumission avis: $e');
      setState(() => _isSubmitting = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateDeliveryPersonRating() async {
    try {
      // Récupérer toutes les notes du livreur
      final reviews = await _supabase
          .from('delivery_reviews')
          .select('rating')
          .eq('delivery_person_id', widget.deliveryPersonId);

      if (reviews.isNotEmpty) {
        final ratings = (reviews as List).map((r) => r['rating'] as int);
        final average = ratings.reduce((a, b) => a + b) / ratings.length;

        // Mettre à jour le profil du livreur
        await _supabase.from('delivery_persons').update({
          'rating': average,
          'review_count': ratings.length,
        }).eq('id', widget.deliveryPersonId);
      }
    } catch (e) {
      debugPrint('Erreur mise à jour rating livreur: $e');
    }
  }

  void _selectRating(int rating) {
    setState(() => _rating = rating);
    _animationController.forward().then((_) => _animationController.reverse());
  }

  @override
  Widget build(BuildContext context) {
    if (_isSubmitted) {
      return _buildSuccessScreen();
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Header avec bouton fermer
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 48),
                  const Text(
                    'Noter la livraison',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    // Photo et nom du livreur
                    _buildDeliveryPersonInfo(),

                    const SizedBox(height: 32),

                    // Message
                    Text(
                      'Comment s\'est passée la livraison ?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 24),

                    // Étoiles de notation
                    _buildRatingStars(),

                    const SizedBox(height: 16),

                    // Texte selon la note
                    _buildRatingText(),

                    const SizedBox(height: 24),

                    // Tags de feedback
                    if (_rating > 0) _buildFeedbackTags(),

                    const SizedBox(height: 24),

                    // Commentaire optionnel
                    if (_rating > 0) _buildCommentField(),
                  ],
                ),
              ),
            ),

            // Bouton valider
            _buildSubmitButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildDeliveryPersonInfo() {
    return Column(
      children: [
        // Photo ou avatar
        Container(
          width: 100,
          height: 100,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.primaryColor.withOpacity(0.1),
            border: Border.all(
              color: AppTheme.primaryColor,
              width: 3,
            ),
          ),
          child: widget.deliveryPersonPhoto != null
              ? ClipOval(
                  child: Image.network(
                    widget.deliveryPersonPhoto!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _buildAvatarIcon(),
                  ),
                )
              : _buildAvatarIcon(),
        ),

        const SizedBox(height: 12),

        // Nom du livreur
        Text(
          widget.deliveryPersonName ?? 'Votre livreur',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),

        const SizedBox(height: 4),

        // Badge livreur
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.delivery_dining,
                size: 16,
                color: AppTheme.primaryColor,
              ),
              const SizedBox(width: 4),
              Text(
                'Livreur AlDi',
                style: TextStyle(
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarIcon() {
    return Icon(
      Icons.person,
      size: 50,
      color: AppTheme.primaryColor,
    );
  }

  Widget _buildRatingStars() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(5, (index) {
        final starIndex = index + 1;
        final isSelected = starIndex <= _rating;

        return GestureDetector(
          onTap: () => _selectRating(starIndex),
          child: AnimatedBuilder(
            animation: _scaleAnimation,
            builder: (context, child) {
              return Transform.scale(
                scale: starIndex == _rating ? _scaleAnimation.value : 1.0,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    isSelected ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 48,
                    color: isSelected ? Colors.amber : Colors.grey[300],
                  ),
                ),
              );
            },
          ),
        );
      }),
    );
  }

  Widget _buildRatingText() {
    String text;
    Color color;

    switch (_rating) {
      case 1:
        text = 'Très mauvais 😞';
        color = Colors.red;
        break;
      case 2:
        text = 'Mauvais 😕';
        color = Colors.orange;
        break;
      case 3:
        text = 'Correct 😐';
        color = Colors.amber;
        break;
      case 4:
        text = 'Bien 😊';
        color = Colors.lightGreen;
        break;
      case 5:
        text = 'Excellent ! 🤩';
        color = Colors.green;
        break;
      default:
        text = 'Touchez pour noter';
        color = Colors.grey;
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: Text(
        text,
        key: ValueKey(_rating),
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildFeedbackTags() {
    final tags = _rating >= 4 ? _positiveTags : _negativeTags;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _rating >= 4
              ? 'Qu\'avez-vous apprécié ?'
              : 'Qu\'est-ce qui pourrait être amélioré ?',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tags.map((tag) {
            final isSelected = _selectedTags.contains(tag);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSelected) {
                    _selectedTags.remove(tag);
                  } else {
                    _selectedTags.add(tag);
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppTheme.primaryColor.withOpacity(0.15)
                      : Colors.grey[100],
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected
                        ? AppTheme.primaryColor
                        : Colors.grey[300]!,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Text(
                  tag,
                  style: TextStyle(
                    color: isSelected ? AppTheme.primaryColor : Colors.grey[700],
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildCommentField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ajouter un commentaire (optionnel)',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _commentController,
          maxLines: 3,
          maxLength: 500,
          decoration: InputDecoration(
            hintText: 'Partagez votre expérience...',
            hintStyle: TextStyle(color: Colors.grey[400]),
            filled: true,
            fillColor: Colors.grey[50],
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey[300]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Bouton passer
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text('Passer'),
              ),
            ),

            const SizedBox(width: 12),

            // Bouton envoyer
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _rating > 0 && !_isSubmitting ? _submitRating : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  disabledBackgroundColor: Colors.grey[300],
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text(
                        'Envoyer',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessScreen() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Animation de succès
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 500),
              builder: (context, value, child) {
                return Transform.scale(
                  scale: value,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle,
                      size: 80,
                      color: Colors.green,
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            const Text(
              'Merci pour votre avis !',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8),

            Text(
              'Votre feedback aide à améliorer\nle service de livraison',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),

            const SizedBox(height: 32),

            // Étoiles données
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                return Icon(
                  index < _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 32,
                  color: index < _rating ? Colors.amber : Colors.grey[300],
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}
