import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:yiika_app/core/services/supabase_service.dart';
import 'package:yiika_app/core/services/cart_service.dart';
import 'package:yiika_app/core/services/user_mode_service.dart';
import 'package:yiika_app/core/services/push_notification_service.dart';
import 'package:yiika_app/core/services/language_service.dart';
import 'package:yiika_app/core/theme/app_theme.dart';
import 'package:yiika_app/core/utils/error_handler.dart';
import 'package:yiika_app/core/l10n/l10n.dart';
import 'package:yiika_app/core/widgets/country_code_picker.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  Country _selectedCountry = CountryData.defaultCountry; // Burkina par défaut

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // Normaliser le numéro de téléphone avec l'indicatif du pays sélectionné
  String _normalizePhone(String phone) {
    String cleaned = phone.replaceAll(RegExp(r'[^\d]'), '');
    
    // Supprimer le 0 initial si présent
    if (cleaned.startsWith('0')) {
      cleaned = cleaned.substring(1);
    }
    
    return '${_selectedCountry.dialCode}$cleaned';
  }

  // Créer un email factice basé sur le téléphone
  String _phoneToEmail(String phone) {
    final cleanPhone = phone.replaceAll(RegExp(r'[^\d]'), '');
    return '$cleanPhone@aldi.local';
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final supabase = SupabaseService.client;
      final normalizedPhone = _normalizePhone(_phoneController.text.trim());
      final fakeEmail = _phoneToEmail(normalizedPhone);
      
      final response = await supabase.auth.signInWithPassword(
        email: fakeEmail,
        password: _passwordController.text,
      );

      if (response.user == null) {
        throw Exception('Utilisateur non trouvé');
      }

      // Récupérer les infos de l'utilisateur pour redirection
      final userData = await supabase
          .from('users')
          .select('user_type')
          .eq('id', response.user!.id)
          .maybeSingle();

      // Transférer le panier local vers le compte (sauf pour livreur)
      final userType = userData?['user_type'] ?? 'customer';
      if (userType != 'delivery') {
        await CartService().transferLocalCartToAccount();
      }

      // Charger la langue préférée de l'utilisateur
      await LanguageService().loadUserLanguage(response.user!.id);

      // Initialiser UserModeService avec le bon mode
      final userModeService = UserModeService();
      await userModeService.initialize(userType);

      // Démarrer les vérifications de notifications push selon le type d'utilisateur
      final pushNotificationService = PushNotificationService();
      if (userType == 'delivery') {
        pushNotificationService.startDeliveryChecks();
      } else if (userType == 'vendor' || userType == 'premium_vendor') {
        pushNotificationService.startVendorChecks();
      } else if (userType == 'customer') {
        pushNotificationService.startClientChecks();
      }

      if (mounted) {
        if (userType == 'delivery') {
          context.go('/delivery/dashboard');
        } else if (userType == 'vendor' || userType == 'premium_vendor') {
          context.go('/vendor/dashboard');
        } else if (userType == 'admin') {
          context.go('/admin/dashboard');
        } else {
          context.go('/home');
        }
      }
    } catch (e) {
      if (mounted) {
        String errorMessage = 'Erreur de connexion';
        
        final errorStr = e.toString().toLowerCase();
        debugPrint('Erreur connexion: $e');
        
        if (errorStr.contains('invalid login credentials') || 
            errorStr.contains('invalid_credentials') ||
            errorStr.contains('invalid')) {
          errorMessage = 'Numéro ou mot de passe incorrect';
        } else if (errorStr.contains('network') || errorStr.contains('connection')) {
          errorMessage = 'Erreur de connexion. Vérifiez votre internet.';
        } else if (errorStr.contains('too many requests') || errorStr.contains('rate')) {
          errorMessage = 'Trop de tentatives. Réessayez plus tard.';
        }
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: AppTheme.errorColor,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showForgotPasswordDialog() {
    final identifierController = TextEditingController();
    final newPasswordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isLoading = false;
    int step = 1; // 1 = saisir téléphone, 2 = saisir nouveau mot de passe
    Country dialogCountry = _selectedCountry; // Utiliser le pays déjà sélectionné

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (dialogContext, setState) => AlertDialog(
          title: Row(
            children: [
              Icon(
                step == 1 ? Icons.phone_android : Icons.lock_reset,
                color: AppTheme.primaryColor,
              ),
              const SizedBox(width: 8),
              Text(step == 1 ? 'Récupération' : 'Nouveau mot de passe'),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (step == 1) ...[
                  const Text(
                    'Entrez votre numéro de téléphone pour réinitialiser votre mot de passe',
                    style: TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      // Sélecteur de pays compact
                      GestureDetector(
                        onTap: () {
                          showModalBottomSheet(
                            context: dialogContext,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (ctx) => Container(
                              height: MediaQuery.of(ctx).size.height * 0.6,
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
                                  const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Text(
                                      'Sélectionner un pays',
                                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView.builder(
                                      itemCount: CountryData.countries.length,
                                      itemBuilder: (_, index) {
                                        final country = CountryData.countries[index];
                                        return ListTile(
                                          leading: Text(country.flag, style: const TextStyle(fontSize: 24)),
                                          title: Text(country.name),
                                          subtitle: Text(country.dialCode),
                                          onTap: () {
                                            setState(() {
                                              dialogCountry = country;
                                              // Reformater le numéro existant
                                              final digits = identifierController.text.replaceAll(RegExp(r'\D'), '');
                                              if (digits.isNotEmpty) {
                                                identifierController.text = PhoneNumberFormatter(phoneLength: country.phoneLength)
                                                    .formatEditUpdate(
                                                      TextEditingValue.empty,
                                                      TextEditingValue(text: digits),
                                                    )
                                                    .text;
                                              }
                                            });
                                            Navigator.pop(ctx);
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey[400]!),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(dialogCountry.flag, style: const TextStyle(fontSize: 18)),
                              const SizedBox(width: 4),
                              Text(dialogCountry.dialCode, style: const TextStyle(fontWeight: FontWeight.w500)),
                              const Icon(Icons.arrow_drop_down, size: 18),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          controller: identifierController,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [
                            PhoneNumberFormatter(phoneLength: dialogCountry.phoneLength),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Numéro',
                            hintText: dialogCountry.phoneHint,
                            prefixIcon: const Icon(Icons.phone),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Numéro invalide';
                            }
                            final digits = value.replaceAll(RegExp(r'\D'), '');
                            if (digits.length < dialogCountry.phoneLength) {
                              return 'Numéro invalide';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  Text(
                    'Téléphone: ${dialogCountry.dialCode} ${identifierController.text}',
                    style: TextStyle(color: Colors.grey[600], fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: newPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Nouveau mot de passe',
                      prefixIcon: const Icon(Icons.lock),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.length < 6) {
                        return 'Minimum 6 caractères';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: confirmPasswordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: 'Confirmer le mot de passe',
                      prefixIcon: const Icon(Icons.lock_outline),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value != newPasswordController.text) {
                        return 'Les mots de passe ne correspondent pas';
                      }
                      return null;
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isLoading ? null : () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            if (step == 2)
              TextButton(
                onPressed: isLoading ? null : () => setState(() => step = 1),
                child: const Text('Retour'),
              ),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;

                      if (step == 1) {
                        // Vérifier si l'utilisateur existe
                        setState(() => isLoading = true);
                        
                        try {
                          final phone = '${dialogCountry.dialCode}${identifierController.text.replaceAll(RegExp(r'[^\d]'), '')}';
                          final fakeEmail = _phoneToEmail(phone);
                          
                          final supabase = SupabaseService.client;
                          final userCheck = await supabase
                              .from('users')
                              .select('id')
                              .eq('phone', phone)
                              .maybeSingle();
                          
                          if (userCheck == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Aucun compte trouvé avec ce numéro'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            setState(() => isLoading = false);
                            return;
                          }
                          
                          setState(() {
                            step = 2;
                            isLoading = false;
                          });
                        } catch (e) {
                          ErrorHandler.showError(context, e);
                          setState(() => isLoading = false);
                        }
                      } else {
                        // Changer le mot de passe
                        setState(() => isLoading = true);
                        
                        try {
                          final phone = '${dialogCountry.dialCode}${identifierController.text.replaceAll(RegExp(r'[^\d]'), '')}';
                          final supabase = SupabaseService.client;
                          
                          // Appeler la Edge Function
                          final response = await supabase.functions.invoke(
                            'reset-password',
                            body: {
                              'identifier': phone,
                              'newPassword': newPasswordController.text,
                            },
                          );
                          
                          if (response.status == 200) {
                            Navigator.pop(dialogContext);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Mot de passe mis à jour ! Vous pouvez vous connecter.'),
                                backgroundColor: Colors.green,
                              ),
                            );
                          } else {
                            final error = response.data?['error'] ?? 'Erreur inconnue';
                            ErrorHandler.showError(context, error);
                            setState(() => isLoading = false);
                          }
                        } catch (e) {
                          ErrorHandler.showError(context, e);
                          setState(() => isLoading = false);
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
              ),
              child: isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(step == 1 ? 'Suivant' : 'Changer'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: AppTheme.primaryColor),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),

                // Logo AlDi
                Center(
                  child: Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryColor.withOpacity(0.2),
                          blurRadius: 20,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Image.asset(
                          'assets/images/logo_aldi.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(
                              Icons.store,
                              size: 60,
                              color: AppTheme.primaryColor,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 32),

                // Titre
                Text(
                  context.tr.welcomeBack,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  context.tr.loginWithPhone,
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 16,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 40),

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
                    const SizedBox(width: 8),
                    // Champ téléphone
                    Expanded(
                      child: TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          PhoneNumberFormatter(phoneLength: _selectedCountry.phoneLength),
                        ],
                        decoration: InputDecoration(
                          labelText: context.tr.phoneNumber,
                          hintText: _selectedCountry.phoneHint,
                          prefixIcon: const Icon(Icons.phone_outlined),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return context.tr.enterPhoneNumber;
                          }
                          final digits = value.replaceAll(RegExp(r'\D'), '');
                          if (digits.length < _selectedCountry.phoneLength) {
                            return context.tr.invalidPhone;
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
                    labelText: context.tr.password,
                    hintText: '••••••••',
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
                      return context.tr.enterPassword;
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 12),

                // Mot de passe oublié
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _showForgotPasswordDialog,
                    child: Text(context.tr.forgotPassword),
                  ),
                ),

                const SizedBox(height: 24),

                // Bouton connexion
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _login,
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
                            context.tr.signIn,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 24),

                // Divider
                Row(
                  children: [
                    Expanded(child: Divider(color: Colors.grey[300])),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        context.tr.or,
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ),
                    Expanded(child: Divider(color: Colors.grey[300])),
                  ],
                ),

                const SizedBox(height: 24),

                // Lien inscription
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      "${context.tr.dontHaveAccount} ",
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                    TextButton(
                      onPressed: () => context.go('/register'),
                      child: Text(
                        context.tr.signUp,
                        style: const TextStyle(fontWeight: FontWeight.bold),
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
}
