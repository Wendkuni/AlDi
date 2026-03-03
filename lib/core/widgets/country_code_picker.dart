import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Modèle pour un pays avec son indicatif téléphonique
class Country {
  final String name;
  final String code; // Code ISO (BF, CI, etc.)
  final String dialCode; // Indicatif (+226, +225, etc.)
  final String flag; // Emoji drapeau
  final int phoneLength; // Nombre de chiffres du numéro (sans indicatif)
  final String phoneFormat; // Format d'affichage (ex: "XX XX XX XX")

  const Country({
    required this.name,
    required this.code,
    required this.dialCode,
    required this.flag,
    this.phoneLength = 8,
    this.phoneFormat = 'XX XX XX XX',
  });
  
  /// Retourne le hint formaté (ex: "70 00 00 00")
  String get phoneHint {
    return phoneFormat.replaceAll('X', '0');
  }
}

/// Formateur de numéro de téléphone avec espaces
class PhoneNumberFormatter extends TextInputFormatter {
  final int phoneLength;
  
  PhoneNumberFormatter({this.phoneLength = 8});
  
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Supprimer tous les caractères non numériques
    String digitsOnly = newValue.text.replaceAll(RegExp(r'\D'), '');
    
    // Limiter à la longueur max
    if (digitsOnly.length > phoneLength) {
      digitsOnly = digitsOnly.substring(0, phoneLength);
    }
    
    // Formater avec des espaces tous les 2 chiffres
    StringBuffer formatted = StringBuffer();
    for (int i = 0; i < digitsOnly.length; i++) {
      if (i > 0 && i % 2 == 0) {
        formatted.write(' ');
      }
      formatted.write(digitsOnly[i]);
    }
    
    String formattedText = formatted.toString();
    
    return TextEditingValue(
      text: formattedText,
      selection: TextSelection.collapsed(offset: formattedText.length),
    );
  }
}

/// Liste des pays supportés (Afrique de l'Ouest prioritaire)
class CountryData {
  static const List<Country> countries = [
    // Afrique de l'Ouest - UEMOA/CEDEAO (prioritaires)
    Country(name: 'Burkina Faso', code: 'BF', dialCode: '+226', flag: '🇧🇫', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Côte d\'Ivoire', code: 'CI', dialCode: '+225', flag: '🇨🇮', phoneLength: 10, phoneFormat: 'XX XX XX XX XX'),
    Country(name: 'Sénégal', code: 'SN', dialCode: '+221', flag: '🇸🇳', phoneLength: 9, phoneFormat: 'XX XXX XX XX'),
    Country(name: 'Mali', code: 'ML', dialCode: '+223', flag: '🇲🇱', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Niger', code: 'NE', dialCode: '+227', flag: '🇳🇪', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Togo', code: 'TG', dialCode: '+228', flag: '🇹🇬', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Bénin', code: 'BJ', dialCode: '+229', flag: '🇧🇯', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Guinée', code: 'GN', dialCode: '+224', flag: '🇬🇳', phoneLength: 9, phoneFormat: 'XXX XX XX XX'),
    Country(name: 'Ghana', code: 'GH', dialCode: '+233', flag: '🇬🇭', phoneLength: 9, phoneFormat: 'XX XXX XXXX'),
    Country(name: 'Nigeria', code: 'NG', dialCode: '+234', flag: '🇳🇬', phoneLength: 10, phoneFormat: 'XXX XXX XXXX'),
    Country(name: 'Cameroun', code: 'CM', dialCode: '+237', flag: '🇨🇲', phoneLength: 9, phoneFormat: 'X XX XX XX XX'),
    Country(name: 'Gabon', code: 'GA', dialCode: '+241', flag: '🇬🇦', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Congo', code: 'CG', dialCode: '+242', flag: '🇨🇬', phoneLength: 9, phoneFormat: 'XX XXX XXXX'),
    Country(name: 'RD Congo', code: 'CD', dialCode: '+243', flag: '🇨🇩', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Mauritanie', code: 'MR', dialCode: '+222', flag: '🇲🇷', phoneLength: 8, phoneFormat: 'XX XX XX XX'),
    Country(name: 'Guinée-Bissau', code: 'GW', dialCode: '+245', flag: '🇬🇼', phoneLength: 7, phoneFormat: 'XXX XXXX'),
    Country(name: 'Cap-Vert', code: 'CV', dialCode: '+238', flag: '🇨🇻', phoneLength: 7, phoneFormat: 'XXX XXXX'),
    Country(name: 'Liberia', code: 'LR', dialCode: '+231', flag: '🇱🇷', phoneLength: 8, phoneFormat: 'XX XXX XXX'),
    Country(name: 'Sierra Leone', code: 'SL', dialCode: '+232', flag: '🇸🇱', phoneLength: 8, phoneFormat: 'XX XXX XXX'),
    Country(name: 'Gambie', code: 'GM', dialCode: '+220', flag: '🇬🇲', phoneLength: 7, phoneFormat: 'XXX XXXX'),
    
    // Afrique du Nord
    Country(name: 'Maroc', code: 'MA', dialCode: '+212', flag: '🇲🇦', phoneLength: 9, phoneFormat: 'XXX XX XX XX'),
    Country(name: 'Algérie', code: 'DZ', dialCode: '+213', flag: '🇩🇿', phoneLength: 9, phoneFormat: 'XXX XX XX XX'),
    Country(name: 'Tunisie', code: 'TN', dialCode: '+216', flag: '🇹🇳', phoneLength: 8, phoneFormat: 'XX XXX XXX'),
    
    // Autres pays africains
    Country(name: 'Rwanda', code: 'RW', dialCode: '+250', flag: '🇷🇼', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Kenya', code: 'KE', dialCode: '+254', flag: '🇰🇪', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Tanzanie', code: 'TZ', dialCode: '+255', flag: '🇹🇿', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Ouganda', code: 'UG', dialCode: '+256', flag: '🇺🇬', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Afrique du Sud', code: 'ZA', dialCode: '+27', flag: '🇿🇦', phoneLength: 9, phoneFormat: 'XX XXX XXXX'),
    
    // Europe (pour la diaspora)
    Country(name: 'France', code: 'FR', dialCode: '+33', flag: '🇫🇷', phoneLength: 9, phoneFormat: 'X XX XX XX XX'),
    Country(name: 'Belgique', code: 'BE', dialCode: '+32', flag: '🇧🇪', phoneLength: 9, phoneFormat: 'XXX XX XX XX'),
    Country(name: 'Suisse', code: 'CH', dialCode: '+41', flag: '🇨🇭', phoneLength: 9, phoneFormat: 'XX XXX XX XX'),
    Country(name: 'Allemagne', code: 'DE', dialCode: '+49', flag: '🇩🇪', phoneLength: 10, phoneFormat: 'XXX XXXXXXX'),
    Country(name: 'Italie', code: 'IT', dialCode: '+39', flag: '🇮🇹', phoneLength: 10, phoneFormat: 'XXX XXX XXXX'),
    Country(name: 'Espagne', code: 'ES', dialCode: '+34', flag: '🇪🇸', phoneLength: 9, phoneFormat: 'XXX XX XX XX'),
    Country(name: 'Portugal', code: 'PT', dialCode: '+351', flag: '🇵🇹', phoneLength: 9, phoneFormat: 'XXX XXX XXX'),
    Country(name: 'Royaume-Uni', code: 'GB', dialCode: '+44', flag: '🇬🇧', phoneLength: 10, phoneFormat: 'XXXX XXXXXX'),
    
    // Amérique du Nord
    Country(name: 'États-Unis', code: 'US', dialCode: '+1', flag: '🇺🇸', phoneLength: 10, phoneFormat: 'XXX XXX XXXX'),
    Country(name: 'Canada', code: 'CA', dialCode: '+1', flag: '🇨🇦', phoneLength: 10, phoneFormat: 'XXX XXX XXXX'),
  ];

  /// Obtenir le pays par défaut (Burkina Faso)
  static Country get defaultCountry => countries.first;

  /// Trouver un pays par son code
  static Country? findByCode(String code) {
    try {
      return countries.firstWhere((c) => c.code == code);
    } catch (e) {
      return null;
    }
  }

  /// Trouver un pays par son indicatif
  static Country? findByDialCode(String dialCode) {
    try {
      return countries.firstWhere((c) => c.dialCode == dialCode);
    } catch (e) {
      return null;
    }
  }
}

/// Widget de sélection de pays avec indicatif téléphonique
class CountryCodePicker extends StatelessWidget {
  final Country selectedCountry;
  final ValueChanged<Country> onChanged;
  final bool showFlag;
  final bool showDialCode;
  final bool showName;
  final Color? textColor;
  final double? fontSize;

  const CountryCodePicker({
    super.key,
    required this.selectedCountry,
    required this.onChanged,
    this.showFlag = true,
    this.showDialCode = true,
    this.showName = false,
    this.textColor,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _showCountryPicker(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey[300]!),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showFlag) ...[
              Text(
                selectedCountry.flag,
                style: TextStyle(fontSize: fontSize ?? 20),
              ),
              const SizedBox(width: 6),
            ],
            if (showDialCode)
              Text(
                selectedCountry.dialCode,
                style: TextStyle(
                  color: textColor ?? Colors.black87,
                  fontSize: fontSize ?? 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            if (showName) ...[
              const SizedBox(width: 4),
              Text(
                selectedCountry.name,
                style: TextStyle(
                  color: textColor ?? Colors.black87,
                  fontSize: fontSize ?? 14,
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              color: textColor ?? Colors.grey[600],
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  void _showCountryPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _CountryPickerModal(
        selectedCountry: selectedCountry,
        onSelected: (country) {
          onChanged(country);
          Navigator.pop(context);
        },
      ),
    );
  }
}

/// Modal de sélection de pays
class _CountryPickerModal extends StatefulWidget {
  final Country selectedCountry;
  final ValueChanged<Country> onSelected;

  const _CountryPickerModal({
    required this.selectedCountry,
    required this.onSelected,
  });

  @override
  State<_CountryPickerModal> createState() => _CountryPickerModalState();
}

class _CountryPickerModalState extends State<_CountryPickerModal> {
  final _searchController = TextEditingController();
  List<Country> _filteredCountries = CountryData.countries;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterCountries(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredCountries = CountryData.countries;
      } else {
        final lowerQuery = query.toLowerCase();
        _filteredCountries = CountryData.countries.where((country) {
          return country.name.toLowerCase().contains(lowerQuery) ||
              country.dialCode.contains(query) ||
              country.code.toLowerCase().contains(lowerQuery);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Titre
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                const Text(
                  'Sélectionner un pays',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          // Recherche
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un pays...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                filled: true,
                fillColor: Colors.grey[50],
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: _filterCountries,
            ),
          ),
          const SizedBox(height: 8),
          // Liste des pays
          Expanded(
            child: ListView.builder(
              itemCount: _filteredCountries.length,
              itemBuilder: (context, index) {
                final country = _filteredCountries[index];
                final isSelected = country.code == widget.selectedCountry.code;
                
                return ListTile(
                  leading: Text(
                    country.flag,
                    style: const TextStyle(fontSize: 28),
                  ),
                  title: Text(
                    country.name,
                    style: TextStyle(
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  subtitle: Text(
                    country.dialCode,
                    style: TextStyle(color: Colors.grey[600]),
                  ),
                  trailing: isSelected
                      ? Icon(Icons.check_circle, color: Theme.of(context).primaryColor)
                      : null,
                  onTap: () => widget.onSelected(country),
                  selected: isSelected,
                  selectedTileColor: Theme.of(context).primaryColor.withOpacity(0.1),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Champ de téléphone avec sélecteur de pays intégré
class PhoneInputWithCountry extends StatelessWidget {
  final TextEditingController controller;
  final Country selectedCountry;
  final ValueChanged<Country> onCountryChanged;
  final String? hintText;
  final String? labelText;
  final String? Function(String?)? validator;
  final bool enabled;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  const PhoneInputWithCountry({
    super.key,
    required this.controller,
    required this.selectedCountry,
    required this.onCountryChanged,
    this.hintText,
    this.labelText,
    this.validator,
    this.enabled = true,
    this.focusNode,
    this.textInputAction,
    this.onFieldSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sélecteur de pays
        CountryCodePicker(
          selectedCountry: selectedCountry,
          onChanged: onCountryChanged,
          showFlag: true,
          showDialCode: true,
        ),
        const SizedBox(width: 8),
        // Champ de téléphone
        Expanded(
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            focusNode: focusNode,
            keyboardType: TextInputType.phone,
            textInputAction: textInputAction,
            onFieldSubmitted: onFieldSubmitted,
            decoration: InputDecoration(
              hintText: hintText ?? 'Numéro de téléphone',
              labelText: labelText,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            validator: validator,
          ),
        ),
      ],
    );
  }

  /// Obtenir le numéro complet avec l'indicatif
  String get fullPhoneNumber {
    final phone = controller.text.replaceAll(RegExp(r'[^\d]'), '');
    return '${selectedCountry.dialCode}$phone';
  }
}
