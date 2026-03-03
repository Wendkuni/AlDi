import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/cart_service.dart';
import 'package:yiika_app/core/services/language_service.dart';
import 'package:yiika_app/core/theme/app_theme.dart';
import 'package:yiika_app/core/widgets/country_code_picker.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptTerms = false;
  
  // Pays sélectionné pour l'indicatif téléphonique
  Country _selectedCountry = CountryData.defaultCountry;
  
  // Type d'utilisateur: 'customer' ou 'vendor'
  String _userType = 'customer';

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // Normaliser le numéro de téléphone
  String _normalizePhone(String phone) {
    // Supprimer tous les espaces et caractères non numériques sauf +
    String cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    
    // Si le numéro commence par 00, remplacer par +
    if (cleaned.startsWith('00')) {
      cleaned = '+${cleaned.substring(2)}';
    }
    
    // Si le numéro ne commence pas par +, ajouter l'indicatif du pays sélectionné
    if (!cleaned.startsWith('+')) {
      // Si le numéro commence par 0, le supprimer
      if (cleaned.startsWith('0')) {
        cleaned = cleaned.substring(1);
      }
      cleaned = '${_selectedCountry.dialCode}$cleaned';
    }
    
    return cleaned;
  }

  // Créer un email factice basé sur le téléphone pour Supabase Auth
  String _phoneToEmail(String phone) {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d]'), '');
    return '$cleanPhone@aldi.local';
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_acceptTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez accepter les conditions d\'utilisation'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService.client;
      final normalizedPhone = _normalizePhone(_phoneController.text.trim());
      final fakeEmail = _phoneToEmail(normalizedPhone);
      
      // Vérifier si le numéro existe déjà
      final existingUser = await supabase
          .from('users')
          .select('id')
          .eq('phone', normalizedPhone)
          .maybeSingle();
      
      if (existingUser != null) {
        throw Exception('Ce numéro de téléphone est déjà utilisé');
      }
      
      // Créer le compte avec Supabase Auth
      final authResponse = await supabase.auth.signUp(
        email: fakeEmail,
        password: _passwordController.text,
        data: {
          'full_name': _nameController.text.trim(),
          'phone': normalizedPhone,
          'user_type': _userType,
        },
      );

      if (authResponse.user == null) {
        throw Exception('Erreur lors de la création du compte');
      }

      // Transférer le panier local vers le compte
      await CartService().transferLocalCartToAccount();

      // Sauvegarder la langue actuelle dans le nouveau compte
      final languageService = LanguageService();
      await languageService.setLanguage(languageService.currentLanguageCode);

      // Session créée directement
      if (mounted) {
        String successMessage;
        switch (_userType) {
          case 'vendor':
            successMessage = 'Compte vendeur créé avec succès!';
            break;
          case 'delivery':
            successMessage = 'Compte livreur créé! Complétez votre profil.';
            break;
          default:
            successMessage = 'Compte créé avec succès!';
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(successMessage),
            backgroundColor: AppTheme.successColor,
          ),
        );
        
        // Rediriger selon le type d'utilisateur
        switch (_userType) {
          case 'vendor':
            context.go('/vendor/dashboard');
            break;
          case 'delivery':
            context.go('/delivery/setup'); // Page de configuration du profil livreur
            break;
          default:
            context.go('/home');
        }
      }
    } catch (e) {
      if (mounted) {
        String errorMessage = 'Erreur lors de l\'inscription';
        
        final errorStr = e.toString().toLowerCase();
        debugPrint('Erreur inscription: $e');
        
        if (errorStr.contains('déjà utilisé') || errorStr.contains('already')) {
          errorMessage = 'Ce numéro de téléphone est déjà utilisé';
        } else if (errorStr.contains('password') && errorStr.contains('weak')) {
          errorMessage = 'Le mot de passe est trop faible';
        } else if (errorStr.contains('password')) {
          errorMessage = 'Le mot de passe doit contenir au moins 6 caractères';
        } else if (errorStr.contains('network') || errorStr.contains('connection') || errorStr.contains('socket')) {
          errorMessage = 'Erreur de connexion. Vérifiez votre internet.';
        } else if (errorStr.contains('rate') || errorStr.contains('limit')) {
          errorMessage = 'Trop de tentatives. Réessayez dans quelques minutes.';
        } else {
          errorMessage = e.toString().replaceAll('Exception: ', '');
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppTheme.errorColor,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/home');
            }
          },
        ),
        title: const Text('Créer un compte'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logo
                Center(
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      Icons.person_add,
                      size: 40,
                      color: Theme.of(context).primaryColor,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                Text(
                  'Rejoignez AlDi',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  'Créez votre compte pour commencer',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 16,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 32),

                // ===== CHOIX DU TYPE D'UTILISATEUR =====
                Text(
                  'Je suis:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.grey[800],
                  ),
                ),
                const SizedBox(height: 12),
                
                // Première ligne: Acheteur et Vendeur
                Row(
                  children: [
                    // Bouton Acheteur
                    Expanded(
                      child: _buildUserTypeCard(
                        type: 'customer',
                        icon: Icons.shopping_bag,
                        title: 'Acheteur',
                        subtitle: 'Je veux acheter',
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Bouton Vendeur
                    Expanded(
                      child: _buildUserTypeCard(
                        type: 'vendor',
                        icon: Icons.store,
                        title: 'Vendeur',
                        subtitle: 'Je veux vendre',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Deuxième ligne: Livreur
                _buildUserTypeCard(
                  type: 'delivery',
                  icon: Icons.delivery_dining,
                  title: 'Livreur',
                  subtitle: 'Je veux livrer des commandes',
                  isWide: true,
                ),

                const SizedBox(height: 24),

                // Nom complet
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Nom complet',
                    hintText: 'Ex: Amadou Ouédraogo',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Veuillez entrer votre nom';
                    }
                    if (value.trim().split(' ').length < 2) {
                      return 'Entrez votre nom et prénom';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // Numéro de téléphone avec sélecteur de pays
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Sélecteur de pays
                    CountryCodePicker(
                      selectedCountry: _selectedCountry,
                      onChanged: (country) {
                        setState(() {
                          _selectedCountry = country;
                          // Reformater le numéro existant avec le nouveau format
                          final digits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
                          if (digits.isNotEmpty) {
                            _phoneController.text = PhoneNumberFormatter(phoneLength: country.phoneLength)
                                .formatEditUpdate(
                                  TextEditingValue.empty,
                                  TextEditingValue(text: digits),
                                )
                                .text;
                          }
                        });
                      },
                    ),
                    const SizedBox(width: 12),
                    // Champ téléphone
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          PhoneNumberFormatter(phoneLength: _selectedCountry.phoneLength),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Numéro de téléphone',
                          hintText: _selectedCountry.phoneHint,
                          prefixIcon: const Icon(Icons.phone_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          helperText: 'Ce numéro sera utilisé pour vous connecter',
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Veuillez entrer votre numéro';
                          }
                          final digits = value.replaceAll(RegExp(r'\D'), '');
                          if (digits.length < _selectedCountry.phoneLength) {
                            return 'Numéro invalide (${_selectedCountry.phoneLength} chiffres requis)';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Mot de passe
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: 'Mot de passe',
                    hintText: 'Min. 6 caractères',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Veuillez entrer un mot de passe';
                    }
                    if (value.length < 6) {
                      return 'Min. 6 caractères requis';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // Confirmer mot de passe
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: 'Confirmer mot de passe',
                    hintText: 'Retapez votre mot de passe',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      ),
                      onPressed: () {
                        setState(() => _obscureConfirmPassword = !_obscureConfirmPassword);
                      },
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  validator: (value) {
                    if (value != _passwordController.text) {
                      return 'Les mots de passe ne correspondent pas';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 16),

                // Conditions d'utilisation
                Row(
                  children: [
                    Checkbox(
                      value: _acceptTerms,
                      onChanged: (value) {
                        setState(() => _acceptTerms = value ?? false);
                      },
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _acceptTerms = !_acceptTerms);
                        },
                        child: Text.rich(
                          TextSpan(
                            text: 'J\'accepte les ',
                            style: TextStyle(color: Colors.grey[600]),
                            children: [
                              TextSpan(
                                text: 'conditions d\'utilisation',
                                style: TextStyle(
                                  color: Theme.of(context).primaryColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Bouton d'inscription
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _register,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            _userType == 'vendor' 
                                ? 'Créer mon compte vendeur'
                                : _userType == 'delivery'
                                    ? 'Créer mon compte livreur'
                                    : 'Créer mon compte',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 24),

                // Lien connexion
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Vous avez déjà un compte? ',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                    TextButton(
                      onPressed: () => context.go('/login'),
                      child: const Text(
                        'Se connecter',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUserTypeCard({
    required String type,
    required IconData icon,
    required String title,
    required String subtitle,
    bool isWide = false,
  }) {
    final isSelected = _userType == type;
    final primaryColor = Theme.of(context).primaryColor;
    
    // Couleur spéciale pour livreur
    Color cardColor;
    if (type == 'delivery') {
      cardColor = isSelected ? Colors.green : Colors.grey[100]!;
    } else {
      cardColor = isSelected ? primaryColor : Colors.grey[100]!;
    }
    
    Color borderColor;
    if (type == 'delivery') {
      borderColor = isSelected ? Colors.green : Colors.grey[300]!;
    } else {
      borderColor = isSelected ? primaryColor : Colors.grey[300]!;
    }
    
    return GestureDetector(
      onTap: () => setState(() => _userType = type),
      child: Container(
        padding: EdgeInsets.symmetric(
          vertical: 16,
          horizontal: isWide ? 24 : 12,
        ),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 2),
        ),
        child: Row(
          mainAxisAlignment: isWide ? MainAxisAlignment.center : MainAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 32,
              color: isSelected ? Colors.white : Colors.grey[600],
            ),
            SizedBox(width: isWide ? 16 : 8),
            Column(
              crossAxisAlignment: isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isSelected ? Colors.white : Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isSelected ? Colors.white70 : Colors.grey[500],
                  ),
                ),
              ],
            ),
            if (type == 'delivery' && isWide) ...[
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white24 : Colors.green.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Nouveau',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : Colors.green,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
