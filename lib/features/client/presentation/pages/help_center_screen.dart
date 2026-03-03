import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';

/// Page du centre d'aide - Questions fréquentes
class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Questions fréquentes'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header info
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.primaryColor.withOpacity(0.1),
                  AppTheme.primaryColor.withOpacity(0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.primaryColor.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.help_outline,
                  color: AppTheme.primaryColor,
                  size: 32,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Trouvez rapidement des réponses aux questions les plus fréquentes',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Section Compte
          _buildSectionTitle('👤 Compte utilisateur'),
          _buildFaqItem(
            'Comment créer un compte ?',
            'Cliquez sur "S\'inscrire" depuis la page d\'accueil, remplissez vos informations (nom, email, téléphone, mot de passe) et validez.',
          ),
          _buildFaqItem(
            'J\'ai oublié mon mot de passe',
            'Sur la page de connexion, cliquez sur "Mot de passe oublié", entrez votre email et suivez les instructions pour réinitialiser votre mot de passe.',
          ),
          _buildFaqItem(
            'Comment modifier mes informations de profil ?',
            'Allez dans "Profil" depuis le menu principal, puis cliquez sur "Modifier le profil" pour mettre à jour vos informations.',
          ),

          const SizedBox(height: 24),

          // Section Commandes
          _buildSectionTitle('🛍️ Commandes et achats'),
          _buildFaqItem(
            'Comment passer une commande ?',
            'Parcourez les produits, ajoutez ceux qui vous intéressent au panier, puis cliquez sur le panier et "Passer commande".',
          ),
          _buildFaqItem(
            'Comment suivre ma commande ?',
            'Allez dans "Mes commandes" depuis le menu principal pour voir le statut de toutes vos commandes en cours et passées.',
          ),
          _buildFaqItem(
            'Puis-je annuler une commande ?',
            'Vous pouvez annuler une commande tant qu\'elle n\'a pas été acceptée par le vendeur. Allez dans "Mes commandes" et cliquez sur "Annuler".',
          ),
          _buildFaqItem(
            'Comment retourner un produit ?',
            'Contactez le vendeur via la messagerie pour discuter du retour. Le vendeur doit accepter le retour selon ses conditions.',
          ),

          const SizedBox(height: 24),

          // Section Paiement
          _buildSectionTitle('💳 Paiement'),
          _buildFaqItem(
            'Quels moyens de paiement sont acceptés ?',
            'Nous acceptons: Espèces à la livraison, Orange Money, Moov Money, Wave, Sank Money et Ligdi Cash.',
          ),
          _buildFaqItem(
            'Le paiement en ligne est-il sécurisé ?',
            'Oui, tous les paiements sont sécurisés et cryptés. Vos informations bancaires ne sont jamais stockées.',
          ),
          _buildFaqItem(
            'Puis-je payer à la livraison ?',
            'Oui, vous pouvez choisir "Espèces" comme mode de paiement lors de la commande.',
          ),

          const SizedBox(height: 24),

          // Section Livraison
          _buildSectionTitle('🚚 Livraison'),
          _buildFaqItem(
            'Quels sont les délais de livraison ?',
            'Les délais dépendent de votre localisation et du mode de livraison choisi. Généralement entre 30 minutes et 2 heures.',
          ),
          _buildFaqItem(
            'Comment suivre ma livraison ?',
            'Si vous avez choisi la livraison AlDi, vous pouvez suivre votre livreur en temps réel sur la carte dans les détails de votre commande.',
          ),
          _buildFaqItem(
            'Les frais de livraison sont-ils inclus ?',
            'Non, les frais de livraison sont calculés selon la distance et affichés avant la confirmation de commande.',
          ),
          _buildFaqItem(
            'Puis-je récupérer ma commande en boutique ?',
            'Oui, lors de la commande, choisissez "Retrait en boutique" pour éviter les frais de livraison.',
          ),

          const SizedBox(height: 24),

          // Section Vendeurs
          _buildSectionTitle('🏪 Boutiques et vendeurs'),
          _buildFaqItem(
            'Comment devenir vendeur ?',
            'Créez un compte, puis basculez en mode vendeur depuis le menu profil. Vous pourrez ensuite créer votre boutique.',
          ),
          _buildFaqItem(
            'Comment contacter un vendeur ?',
            'Cliquez sur "Messages" pour accéder à vos conversations avec les vendeurs ou envoyez un message depuis la page boutique.',
          ),
          _buildFaqItem(
            'Que signifie le badge "Certifié" ?',
            'Le badge certifié indique que le vendeur a fourni ses documents officiels (CNIB, registre de commerce) vérifiés par nos équipes.',
          ),
          _buildFaqItem(
            'Comment signaler un vendeur ?',
            'Allez sur la page de la boutique et cliquez sur "Signaler" pour nous faire part d\'un problème avec ce vendeur.',
          ),

          const SizedBox(height: 24),

          // Section Messages
          _buildSectionTitle('💬 Messagerie'),
          _buildFaqItem(
            'Comment envoyer un message à un vendeur ?',
            'Accédez à la section "Messages" depuis le menu et sélectionnez le vendeur ou cliquez sur "Contacter" depuis la page boutique.',
          ),
          _buildFaqItem(
            'Les vendeurs voient-ils mes messages immédiatement ?',
            'Oui, les vendeurs reçoivent une notification en temps réel lorsque vous leur envoyez un message.',
          ),

          const SizedBox(height: 24),

          // Section Technique
          _buildSectionTitle('⚙️ Technique'),
          _buildFaqItem(
            'L\'application ne fonctionne pas correctement',
            'Essayez de fermer et relancer l\'application. Si le problème persiste, vérifiez votre connexion internet ou mettez à jour l\'application.',
          ),
          _buildFaqItem(
            'Mes photos ne se chargent pas',
            'Vérifiez votre connexion internet. Les images nécessitent une connexion stable pour se charger.',
          ),
          _buildFaqItem(
            'Comment activer les notifications ?',
            'Allez dans les paramètres de votre téléphone > Applications > AlDi > Notifications et activez-les.',
          ),

          const SizedBox(height: 32),

          // Contact support
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.support_agent,
                  size: 48,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Vous n\'avez pas trouvé votre réponse ?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Notre équipe support est disponible pour vous aider',
                  style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(
          question,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
        children: [
          Text(
            answer,
            style: TextStyle(
              color: Colors.grey[700],
              fontSize: 14,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
