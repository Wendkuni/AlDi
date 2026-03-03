import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'dart:math' as math;
import '../../../../core/theme/app_theme.dart';
import '../../data/gamification_service.dart';
import '../../domain/user_points_model.dart';

class SpinWheelPage extends StatefulWidget {
  const SpinWheelPage({super.key});

  @override
  State<SpinWheelPage> createState() => _SpinWheelPageState();
}

class _SpinWheelPageState extends State<SpinWheelPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  
  UserPointsModel? _userPoints;
  bool _isLoading = true;
  bool _isSpinning = false;
  int _spinsToday = 0;
  static const int _maxSpinsPerDay = 3;
  static const int _spinCost = 50; // Points nécessaires pour jouer
  
  // Segments de la roue avec probabilités
  final List<WheelSegment> _segments = [
    WheelSegment(label: '10 pts', value: 10, type: 'points', color: Colors.green, probability: 25),
    WheelSegment(label: '25 pts', value: 25, type: 'points', color: Colors.blue, probability: 20),
    WheelSegment(label: '50 pts', value: 50, type: 'points', color: Colors.purple, probability: 15),
    WheelSegment(label: '100 pts', value: 100, type: 'points', color: Colors.orange, probability: 10),
    WheelSegment(label: '-5%', value: 5, type: 'coupon_percent', color: Colors.red, probability: 10),
    WheelSegment(label: '-10%', value: 10, type: 'coupon_percent', color: Colors.pink, probability: 5),
    WheelSegment(label: '500F', value: 500, type: 'coupon_fixed', color: Colors.teal, probability: 8),
    WheelSegment(label: 'Perdu', value: 0, type: 'nothing', color: Colors.grey, probability: 7),
  ];
  
  double _currentRotation = 0;
  WheelSegment? _result;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 5),
      vsync: this,
    );
    // Configurer le listener une seule fois
    _controller.addStatusListener(_onAnimationComplete);
    _loadData();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onAnimationComplete);
    _controller.dispose();
    super.dispose();
  }

  WheelSegment? _pendingResult;
  
  void _onAnimationComplete(AnimationStatus status) async {
    if (status == AnimationStatus.completed && _pendingResult != null) {
      final result = _pendingResult!;
      _pendingResult = null;
      
      setState(() {
        _result = result;
        _isSpinning = false;
        _spinsToday++;
      });
      
      // Enregistrer le résultat
      try {
        await GamificationService.recordSpinResult(
          rewardType: result.type,
          value: result.value,
          label: result.label,
        );
      } catch (e) {
        debugPrint('Erreur enregistrement spin: $e');
      }
      
      // Recharger les points
      await _loadData();
      
      // Afficher le résultat
      if (mounted) {
        _showResultDialog(result);
      }
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    
    try {
      final points = await GamificationService.getUserPoints();
      final spins = await GamificationService.getSpinsToday();
      
      debugPrint('📊 Points chargés: ${points?.availablePoints ?? 0}, Spins aujourd\'hui: $spins');
      
      if (mounted) {
        setState(() {
          _userPoints = points;
          _spinsToday = spins;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('❌ Erreur chargement points: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur chargement: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  WheelSegment _getRandomSegment() {
    final random = math.Random();
    int totalProbability = _segments.fold(0, (sum, s) => sum + s.probability);
    int randomValue = random.nextInt(totalProbability);
    
    int cumulative = 0;
    for (var segment in _segments) {
      cumulative += segment.probability;
      if (randomValue < cumulative) {
        return segment;
      }
    }
    return _segments.last;
  }

  Future<void> _spin() async {
    if (_isSpinning) return;
    
    if (_userPoints == null || _userPoints!.availablePoints < _spinCost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Vous avez besoin de $_spinCost points pour jouer'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    if (_spinsToday >= _maxSpinsPerDay) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous avez atteint le maximum de tours aujourd\'hui'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() {
      _isSpinning = true;
      _result = null;
    });

    // Déduire les points AVANT le spin
    try {
      final deducted = await GamificationService.deductPoints(_spinCost, 'spin_wheel');
      if (!deducted) {
        debugPrint('❌ Échec déduction points');
        if (mounted) {
          setState(() => _isSpinning = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Erreur: impossible de déduire les points'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
      debugPrint('✅ Points déduits: $_spinCost');
    } catch (e) {
      debugPrint('❌ Erreur déduction: $e');
      if (mounted) {
        setState(() => _isSpinning = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    
    // Déterminer le résultat
    final result = _getRandomSegment();
    _pendingResult = result; // Stocker pour le listener
    
    final segmentIndex = _segments.indexOf(result);
    final segmentAngle = 2 * math.pi / _segments.length;
    
    // Calculer l'angle final (plusieurs tours + position du segment)
    final random = math.Random();
    final extraSpins = 5 + random.nextInt(3); // 5-7 tours complets
    final targetAngle = extraSpins * 2 * math.pi + 
        (2 * math.pi - (segmentIndex * segmentAngle + segmentAngle / 2));
    
    _animation = Tween<double>(
      begin: 0,
      end: targetAngle,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));
    
    _animation.addListener(() {
      if (mounted) {
        setState(() {
          _currentRotation = _animation.value;
        });
      }
    });
    
    _controller.reset();
    _controller.forward();
  }

  void _showResultDialog(WheelSegment result) {
    String title;
    String message;
    IconData icon;
    Color color;
    
    switch (result.type) {
      case 'points':
        title = 'Félicitations ! 🎉';
        message = 'Vous avez gagné ${result.value} points !';
        icon = Icons.stars;
        color = Colors.amber;
        break;
      case 'coupon_percent':
        title = 'Super ! 🎁';
        message = 'Vous avez gagné un coupon de -${result.value}% !';
        icon = Icons.local_offer;
        color = Colors.green;
        break;
      case 'coupon_fixed':
        title = 'Génial ! 💰';
        message = 'Vous avez gagné un coupon de ${result.value} FCFA !';
        icon = Icons.money;
        color = Colors.blue;
        break;
      default:
        title = 'Pas de chance 😕';
        message = 'Retentez votre chance !';
        icon = Icons.refresh;
        color = Colors.grey;
    }
    
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 60, color: color),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text('Super !'),
            ),
          ),
        ],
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
        title: const Text('Roue de la Fortune'),
        actions: [
          if (_userPoints != null)
            Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.2),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(Icons.stars, color: Colors.amber, size: 18),
                  const SizedBox(width: 4),
                  Text(
                    '${_userPoints!.availablePoints}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  // Info card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.primaryColor.withOpacity(0.1),
                          Colors.purple.withOpacity(0.1),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.casino, color: Colors.purple, size: 32),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Tentez votre chance !',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Coût: $_spinCost pts • Tours restants: ${_maxSpinsPerDay - _spinsToday}/$_maxSpinsPerDay',
                                style: TextStyle(
                                  color: Colors.grey[600],
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  
                  // La roue
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      // Indicateur (flèche)
                      Positioned(
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_drop_down,
                            color: Colors.white,
                            size: 30,
                          ),
                        ),
                      ),
                      
                      // Roue
                      Transform.rotate(
                        angle: _currentRotation,
                        child: Container(
                          width: 300,
                          height: 300,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.2),
                                blurRadius: 20,
                                spreadRadius: 5,
                              ),
                            ],
                          ),
                          child: CustomPaint(
                            size: const Size(300, 300),
                            painter: WheelPainter(segments: _segments),
                          ),
                        ),
                      ),
                      
                      // Bouton central
                      GestureDetector(
                        onTap: _isSpinning ? null : _spin,
                        child: Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppTheme.primaryColor,
                                AppTheme.primaryColor.withOpacity(0.8),
                              ],
                            ),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryColor.withOpacity(0.4),
                                blurRadius: 15,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Center(
                            child: _isSpinning
                                ? const SizedBox(
                                    width: 30,
                                    height: 30,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 3,
                                    ),
                                  )
                                : const Text(
                                    'GO!',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 24,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  
                  // Légende des prix
                  const Text(
                    'Prix à gagner',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _segments.map((segment) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: segment.color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: segment.color.withOpacity(0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: segment.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              segment.label,
                              style: TextStyle(
                                color: segment.color,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 30),
                  
                  // Bouton vers boutique
                  OutlinedButton.icon(
                    onPressed: () => context.push('/points-shop'),
                    icon: const Icon(Icons.store),
                    label: const Text('Boutique de Points'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class WheelSegment {
  final String label;
  final int value;
  final String type; // points, coupon_percent, coupon_fixed, nothing
  final Color color;
  final int probability;

  WheelSegment({
    required this.label,
    required this.value,
    required this.type,
    required this.color,
    required this.probability,
  });
}

class WheelPainter extends CustomPainter {
  final List<WheelSegment> segments;

  WheelPainter({required this.segments});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final sweepAngle = 2 * math.pi / segments.length;
    
    for (int i = 0; i < segments.length; i++) {
      final paint = Paint()
        ..color = segments[i].color
        ..style = PaintingStyle.fill;
      
      final startAngle = i * sweepAngle - math.pi / 2;
      
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        true,
        paint,
      );
      
      // Bordure
      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        true,
        borderPaint,
      );
      
      // Texte
      final textAngle = startAngle + sweepAngle / 2;
      final textRadius = radius * 0.65;
      final textX = center.dx + textRadius * math.cos(textAngle);
      final textY = center.dy + textRadius * math.sin(textAngle);
      
      canvas.save();
      canvas.translate(textX, textY);
      canvas.rotate(textAngle + math.pi / 2);
      
      final textPainter = TextPainter(
        text: TextSpan(
          text: segments[i].label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(
                color: Colors.black45,
                blurRadius: 2,
                offset: Offset(1, 1),
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      );
      
      textPainter.layout();
      textPainter.paint(
        canvas,
        Offset(-textPainter.width / 2, -textPainter.height / 2),
      );
      
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
