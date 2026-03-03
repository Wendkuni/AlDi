import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/image_compression_service.dart';

/// Widget de sélection d'images avec compression automatique style WhatsApp
class ImagePickerWidget extends StatefulWidget {
  /// Nombre maximum d'images
  final int maxImages;
  
  /// Callback quand les images sont prêtes
  final Function(List<Uint8List> images) onImagesSelected;
  
  /// Images déjà existantes (URLs)
  final List<String>? existingImages;
  
  /// Callback pour supprimer une image existante
  final Function(int index)? onExistingImageRemoved;
  
  /// Type de compression (product, chat, profile)
  final ImageCompressionType compressionType;
  
  /// Afficher la progression de compression
  final bool showProgress;
  
  /// Taille des miniatures
  final double thumbnailSize;

  const ImagePickerWidget({
    super.key,
    this.maxImages = 5,
    required this.onImagesSelected,
    this.existingImages,
    this.onExistingImageRemoved,
    this.compressionType = ImageCompressionType.product,
    this.showProgress = true,
    this.thumbnailSize = 100,
  });

  @override
  State<ImagePickerWidget> createState() => _ImagePickerWidgetState();
}

class _ImagePickerWidgetState extends State<ImagePickerWidget> {
  final _compressionService = ImageCompressionService();
  final List<Uint8List> _compressedImages = [];
  bool _isCompressing = false;
  int _currentIndex = 0;
  int _totalImages = 0;
  String _compressionStatus = '';

  int get _remainingSlots {
    final existingCount = widget.existingImages?.length ?? 0;
    return widget.maxImages - existingCount - _compressedImages.length;
  }

  bool get _canAddMore => _remainingSlots > 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Titre avec compteur
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Photos (${_getTotalCount()}/${widget.maxImages})',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_canAddMore)
              TextButton.icon(
                onPressed: _isCompressing ? null : _showImageSourceDialog,
                icon: const Icon(Icons.add_photo_alternate, size: 20),
                label: const Text('Ajouter'),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Grille d'images
        if (_getTotalCount() > 0 || _isCompressing)
          SizedBox(
            height: widget.thumbnailSize + 8,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                // Images existantes
                if (widget.existingImages != null)
                  ...widget.existingImages!.asMap().entries.map(
                    (entry) => _buildExistingImageTile(entry.key, entry.value),
                  ),
                
                // Nouvelles images compressées
                ..._compressedImages.asMap().entries.map(
                  (entry) => _buildNewImageTile(entry.key, entry.value),
                ),
                
                // Bouton ajouter
                if (_canAddMore && !_isCompressing)
                  _buildAddButton(),
              ],
            ),
          )
        else
          // Placeholder si aucune image
          _buildEmptyPlaceholder(),

        // Barre de progression
        if (_isCompressing && widget.showProgress)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: _totalImages > 0 ? _currentIndex / _totalImages : null,
                  backgroundColor: Colors.grey[200],
                ),
                const SizedBox(height: 4),
                Text(
                  _compressionStatus,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),

        // Info compression
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _getCompressionInfo(),
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey[500],
            ),
          ),
        ),
      ],
    );
  }

  int _getTotalCount() {
    return (widget.existingImages?.length ?? 0) + _compressedImages.length;
  }

  String _getCompressionInfo() {
    switch (widget.compressionType) {
      case ImageCompressionType.chat:
        return '📷 Compression chat: max 100 Ko/image';
      case ImageCompressionType.profile:
        return '📷 Photo profil: max 50 Ko';
      case ImageCompressionType.product:
        return '📷 Compression WhatsApp: qualité optimisée';
    }
  }

  Widget _buildExistingImageTile(int index, String url) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              url,
              width: widget.thumbnailSize,
              height: widget.thumbnailSize,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: widget.thumbnailSize,
                height: widget.thumbnailSize,
                color: Colors.grey[200],
                child: const Icon(Icons.broken_image, color: Colors.grey),
              ),
            ),
          ),
          // Bouton supprimer
          if (widget.onExistingImageRemoved != null)
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                onTap: () => widget.onExistingImageRemoved!(index),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.close,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNewImageTile(int index, Uint8List bytes) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.memory(
              bytes,
              width: widget.thumbnailSize,
              height: widget.thumbnailSize,
              fit: BoxFit.cover,
            ),
          ),
          // Badge taille
          Positioned(
            bottom: 4,
            left: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _formatSize(bytes.length),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                ),
              ),
            ),
          ),
          // Bouton supprimer
          Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
              onTap: () => _removeNewImage(index),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.close,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButton() {
    return GestureDetector(
      onTap: _showImageSourceDialog,
      child: Container(
        width: widget.thumbnailSize,
        height: widget.thumbnailSize,
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey[300]!, style: BorderStyle.solid),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo, color: Colors.grey[500], size: 28),
            const SizedBox(height: 4),
            Text(
              'Ajouter',
              style: TextStyle(fontSize: 10, color: Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyPlaceholder() {
    return GestureDetector(
      onTap: _showImageSourceDialog,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!, style: BorderStyle.solid),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate, color: Colors.grey[400], size: 40),
            const SizedBox(height: 8),
            Text(
              'Ajouter des photos',
              style: TextStyle(color: Colors.grey[500]),
            ),
            Text(
              'Compression automatique WhatsApp',
              style: TextStyle(fontSize: 12, color: Colors.grey[400]),
            ),
          ],
        ),
      ),
    );
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Galerie'),
              subtitle: Text('Sélectionner jusqu\'à $_remainingSlots photos'),
              onTap: () {
                Navigator.pop(context);
                _pickImages(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Appareil photo'),
              onTap: () {
                Navigator.pop(context);
                _pickImages(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImages(ImageSource source) async {
    final picker = ImagePicker();
    List<XFile> picked = [];

    if (source == ImageSource.gallery) {
      picked = await picker.pickMultiImage(
        maxWidth: 2000,
        maxHeight: 2000,
        limit: _remainingSlots,
      );
    } else {
      final single = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 2000,
        maxHeight: 2000,
      );
      if (single != null) picked = [single];
    }

    if (picked.isEmpty) return;

    await _compressImages(picked);
  }

  Future<void> _compressImages(List<XFile> images) async {
    setState(() {
      _isCompressing = true;
      _currentIndex = 0;
      _totalImages = images.length;
      _compressionStatus = 'Compression en cours...';
    });

    final newImages = <Uint8List>[];

    for (int i = 0; i < images.length; i++) {
      setState(() {
        _currentIndex = i + 1;
        _compressionStatus = 'Compression ${i + 1}/${images.length}...';
      });

      final bytes = await images[i].readAsBytes();
      Uint8List? compressed;

      switch (widget.compressionType) {
        case ImageCompressionType.chat:
          compressed = await _compressionService.compressForChat(bytes);
          break;
        case ImageCompressionType.profile:
          compressed = await _compressionService.compressForProfile(bytes);
          break;
        case ImageCompressionType.product:
          compressed = await _compressionService.compressForProduct(bytes);
          break;
      }

      if (compressed != null) {
        newImages.add(compressed);
      }
    }

    setState(() {
      _compressedImages.addAll(newImages);
      _isCompressing = false;
      _compressionStatus = '';
    });

    // Notifier le parent
    widget.onImagesSelected(List.from(_compressedImages));
  }

  void _removeNewImage(int index) {
    setState(() {
      _compressedImages.removeAt(index);
    });
    widget.onImagesSelected(List.from(_compressedImages));
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }
}

/// Types de compression
enum ImageCompressionType {
  product,  // 200 Ko max, haute qualité
  chat,     // 100 Ko max, qualité moyenne
  profile,  // 50 Ko max, miniature
}

/// Widget simplifié pour sélectionner une seule image avec compression
class SingleImagePicker extends StatefulWidget {
  final Function(Uint8List? image) onImageSelected;
  final String? existingImageUrl;
  final ImageCompressionType compressionType;
  final double size;
  final BorderRadius? borderRadius;

  const SingleImagePicker({
    super.key,
    required this.onImageSelected,
    this.existingImageUrl,
    this.compressionType = ImageCompressionType.profile,
    this.size = 120,
    this.borderRadius,
  });

  @override
  State<SingleImagePicker> createState() => _SingleImagePickerState();
}

class _SingleImagePickerState extends State<SingleImagePicker> {
  final _compressionService = ImageCompressionService();
  Uint8List? _selectedImage;
  bool _isCompressing = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _isCompressing ? null : _pickImage,
      child: Stack(
        children: [
          Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: widget.borderRadius ?? BorderRadius.circular(widget.size / 2),
              image: _getDecorationImage(),
            ),
            child: _buildContent(),
          ),
          // Badge édition
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).primaryColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Icon(
                _selectedImage != null || widget.existingImageUrl != null
                    ? Icons.edit
                    : Icons.add_a_photo,
                color: Colors.white,
                size: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  DecorationImage? _getDecorationImage() {
    if (_selectedImage != null) {
      return DecorationImage(
        image: MemoryImage(_selectedImage!),
        fit: BoxFit.cover,
      );
    }
    if (widget.existingImageUrl != null) {
      return DecorationImage(
        image: NetworkImage(widget.existingImageUrl!),
        fit: BoxFit.cover,
      );
    }
    return null;
  }

  Widget _buildContent() {
    if (_isCompressing) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (_selectedImage == null && widget.existingImageUrl == null) {
      return Icon(
        Icons.person,
        size: widget.size * 0.4,
        color: Colors.grey[400],
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Appareil photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            if (_selectedImage != null || widget.existingImageUrl != null)
              ListTile(
                leading: const Icon(Icons.delete, color: Colors.red),
                title: const Text('Supprimer', style: TextStyle(color: Colors.red)),
                onTap: () {
                  Navigator.pop(context);
                  setState(() => _selectedImage = null);
                  widget.onImageSelected(null);
                },
              ),
          ],
        ),
      ),
    );

    if (source == null) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1000,
      maxHeight: 1000,
    );

    if (picked == null) return;

    setState(() => _isCompressing = true);

    final bytes = await picked.readAsBytes();
    Uint8List? compressed;

    switch (widget.compressionType) {
      case ImageCompressionType.chat:
        compressed = await _compressionService.compressForChat(bytes);
        break;
      case ImageCompressionType.profile:
        compressed = await _compressionService.compressForProfile(bytes);
        break;
      case ImageCompressionType.product:
        compressed = await _compressionService.compressForProduct(bytes);
        break;
    }

    setState(() {
      _selectedImage = compressed;
      _isCompressing = false;
    });

    widget.onImageSelected(compressed);
  }
}
