import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';

/// Page À propos avec une UI moderne et attrayante
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // App Bar avec effet parallax
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              title: const Text(
                'À propos',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  shadows: [
                    Shadow(
                      color: Colors.black26,
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primaryColor,
                      AppTheme.secondaryColor,
                      AppTheme.primaryColor.withOpacity(0.8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    // Pattern décoratif
                    Positioned(
                      top: -50,
                      right: -50,
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.1),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: -30,
                      left: -30,
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withOpacity(0.1),
                        ),
                      ),
                    ),
                    // Logo centré
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 20,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.store,
                          size: 50,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          
          // Contenu
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nom de l'app et version
                  Center(
                    child: Column(
                      children: [
                        Text(
                          'AlDi Marketplace',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Version 1.0.0',
                            style: TextStyle(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Description
                  _buildSection(
                    icon: Icons.info_outline,
                    title: 'Notre Mission',
                    content: 'AlDi est une plateforme de marketplace innovante qui connecte les acheteurs et vendeurs du Burkina Faso. Notre mission est de faciliter le commerce local et de permettre à chacun d\'accéder à une large gamme de produits de qualité.',
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Fonctionnalités
                  _buildSection(
                    icon: Icons.star_outline,
                    title: 'Fonctionnalités',
                    child: Column(
                      children: [
                        _buildFeatureItem(
                          Icons.live_tv,
                          'Lives Shopping',
                          'Découvrez des produits en direct avec les vendeurs',
                        ),
                        _buildFeatureItem(
                          Icons.delivery_dining,
                          'Livraison rapide',
                          'Service de livraison fiable et rapide',
                        ),
                        _buildFeatureItem(
                          Icons.chat,
                          'Chat en direct',
                          'Communiquez directement avec les vendeurs',
                        ),
                        _buildFeatureItem(
                          Icons.security,
                          'Paiement sécurisé',
                          'Transactions sûres et protégées',
                        ),
                        _buildFeatureItem(
                          Icons.flash_on,
                          'Ventes flash',
                          'Profitez d\'offres exceptionnelles',
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Statistiques
                  _buildSection(
                    icon: Icons.trending_up,
                    title: 'AlDi en chiffres',
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildStatItem('1000+', 'Vendeurs'),
                        ),
                        Expanded(
                          child: _buildStatItem('50K+', 'Produits'),
                        ),
                        Expanded(
                          child: _buildStatItem('100K+', 'Utilisateurs'),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Équipe
                  _buildSection(
                    icon: Icons.people_outline,
                    title: 'L\'équipe',
                    content: 'AlDi est développé par une équipe passionnée de professionnels dédiés à révolutionner le commerce en ligne au Burkina Faso. Nous travaillons chaque jour pour améliorer votre expérience.',
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Contact
                  _buildSection(
                    icon: Icons.contact_mail,
                    title: 'Nous contacter',
                    child: Column(
                      children: [
                        _buildContactItem(Icons.email, 'contact@aldi.bf'),
                        _buildContactItem(Icons.phone, '+226 XX XX XX XX'),
                        _buildContactItem(Icons.location_on, 'Ouagadougou, Burkina Faso'),
                        _buildContactItem(Icons.language, 'www.aldi.bf'),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 24),
                  
                  // Réseaux sociaux
                  _buildSection(
                    icon: Icons.share,
                    title: 'Suivez-nous',
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildSocialButton(Icons.facebook, Colors.blue),
                        const SizedBox(width: 16),
                        _buildSocialButton(Icons.camera_alt, Colors.pink),
                        const SizedBox(width: 16),
                        _buildSocialButton(Icons.play_circle_fill, Colors.red),
                        const SizedBox(width: 16),
                        _buildSocialButton(Icons.alternate_email, Colors.lightBlue),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Footer
                  Center(
                    child: Column(
                      children: [
                        Text(
                          '© 2026 AlDi Marketplace',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tous droits réservés',
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Made with ❤️ in Burkina Faso',
                          style: TextStyle(
                            color: Colors.grey[500],
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required IconData icon,
    required String title,
    String? content,
    Widget? child,
  }) {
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: AppTheme.primaryColor,
                  size: 24,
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
          ),
          const SizedBox(height: 16),
          if (content != null)
            Text(
              content,
              style: TextStyle(
                color: Colors.grey[700],
                height: 1.6,
              ),
            ),
          if (child != null) child,
        ],
      ),
    );
  }

  Widget _buildFeatureItem(IconData icon, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.secondaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: AppTheme.secondaryColor,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                  ),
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
        ],
      ),
    );
  }

  Widget _buildStatItem(String value, String label) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.primaryColor, size: 20),
          const SizedBox(width: 12),
          Text(
            text,
            style: TextStyle(color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }

  Widget _buildSocialButton(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }
}
