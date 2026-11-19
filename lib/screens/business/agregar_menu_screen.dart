import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

/// Modal / Pantalla para registrar un producto o platillo en el menú del local
class AgregarMenuScreen extends StatefulWidget {
  final Map<String, dynamic>? productoExistente;

  /// Hook para pruebas unitarias de selección de imágenes
  @visibleForTesting
  static Future<XFile?> Function(ImageSource source)? mockPickImage;

  const AgregarMenuScreen({super.key, this.productoExistente});

  @override
  State<AgregarMenuScreen> createState() => _AgregarMenuScreenState();
}

class _AgregarMenuScreenState extends State<AgregarMenuScreen> {
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _precioController = TextEditingController();
  final TextEditingController _descripcionController = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  XFile? _selectedImage;
  String? _fotoUrl;
  int _charCount = 0;

  @override
  void initState() {
    super.initState();
    if (widget.productoExistente != null) {
      final p = widget.productoExistente!;
      _nombreController.text = (p['nombre'] ?? '').toString();
      _precioController.text = (p['precio'] ?? '').toString();
      _descripcionController.text = (p['descripcion'] ?? '').toString();
      _fotoUrl = p['foto_url']?.toString() ?? p['foto_path']?.toString();
      _charCount = _descripcionController.text.length;
    }

    _descripcionController.addListener(() {
      if (mounted) {
        setState(() {
          _charCount = _descripcionController.text.length;
        });
      }
    });
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _precioController.dispose();
    _descripcionController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      XFile? image;
      if (AgregarMenuScreen.mockPickImage != null) {
        image = await AgregarMenuScreen.mockPickImage!(ImageSource.gallery);
      } else {
        image = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 900,
          imageQuality: 85,
        );
      }

      if (image != null && mounted) {
        setState(() {
          _selectedImage = image;
          _fotoUrl = null;
        });
      }
    } catch (e) {
      debugPrint('Error al seleccionar imagen para el menú: $e');
    }
  }

  void _guardarProducto() {
    final nombre = _nombreController.text.trim();
    final precioStr = _precioController.text.trim().replaceAll(',', '.');
    final precio = double.tryParse(precioStr);

    if (nombre.isEmpty) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor ingresa el nombre del producto.'),
          backgroundColor: Color(0xFFF05A24),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (precio == null || precio <= 0) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor ingresa un precio válido.'),
          backgroundColor: Color(0xFFF05A24),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    Navigator.pop(context, {
      'nombre': nombre,
      'precio': precio,
      'descripcion': _descripcionController.text.trim(),
      'foto_file': _selectedImage,
      'foto_path': _selectedImage?.path,
      'foto_url': _fotoUrl,
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF141311) : const Color(0xFFF8F9FA);
    final cardBg = isDark ? const Color(0xFF22201D) : Colors.white;
    final textPrimary = isDark ? const Color(0xFFF5F2EB) : const Color(0xFF1A1A1A);
    final textSecondary = isDark ? const Color(0xFFA8A39A) : const Color(0xFF6B7280);
    final borderColor = isDark ? const Color(0xFF3A3631) : const Color(0xFFEBE6DC);
    const orangePrimary = Color(0xFFF05A24);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: scaffoldBg,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, size: 26, color: textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Agregar al Menú',
          style: GoogleFonts.rubik(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cuadro centrado 1:1 con borde punteado y selector de foto
              Center(
                child: GestureDetector(
                  onTap: _pickImage,
                  child: Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(isDark ? 30 : 6),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(12),
                    child: CustomPaint(
                      painter: _DottedBorderPainter(
                        color: isDark ? orangePrimary.withAlpha(90) : const Color(0xFFF7C7B0),
                        strokeWidth: 1.5,
                        dashLength: 5,
                        gapLength: 3,
                        radius: 18,
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2A231E) : const Color(0xFFFFF6F2),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: _buildImagePreview(orangePrimary, textSecondary),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // Tarjeta: Nombre del producto
              _buildInputCard(
                cardBg: cardBg,
                borderColor: borderColor,
                label: 'Nombre del producto',
                textPrimary: textPrimary,
                child: TextField(
                  controller: _nombreController,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: textPrimary,
                  ),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    hintText: 'Ej. Orden de tacos al pastor',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: textSecondary.withAlpha(160),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Tarjeta: Precio
              _buildInputCard(
                cardBg: cardBg,
                borderColor: borderColor,
                label: 'Precio',
                textPrimary: textPrimary,
                child: Row(
                  children: [
                    Text(
                      '\$ MXN',
                      style: GoogleFonts.rubik(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _precioController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 4),
                          hintText: '0.00',
                          hintStyle: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            color: textSecondary.withAlpha(160),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Tarjeta: Descripción breve (contador en vivo 0/120)
              _buildInputCard(
                cardBg: cardBg,
                borderColor: borderColor,
                label: 'Descripción breve',
                textPrimary: textPrimary,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    TextField(
                      controller: _descripcionController,
                      maxLines: 3,
                      maxLength: 120,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: textPrimary,
                      ),
                      decoration: InputDecoration(
                        counterText: '',
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 4),
                        hintText: 'Ej. Incluye 5 piezas con cebolla, cilantro, piña y salsa de la casa',
                        hintStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: textSecondary.withAlpha(160),
                          height: 1.35,
                        ),
                      ),
                    ),
                    Text(
                      '$_charCount/120',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // Botón inferior naranja: "Guardar producto"
              ElevatedButton(
                onPressed: _guardarProducto,
                style: ElevatedButton.styleFrom(
                  backgroundColor: orangePrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                child: Text(
                  'Guardar producto',
                  style: GoogleFonts.rubik(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview(Color orangePrimary, Color textSecondary) {
    if (_selectedImage != null) {
      if (kIsWeb || _selectedImage!.path.startsWith('http')) {
        return Image.network(
          _selectedImage!.path,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        return Image.file(
          File(_selectedImage!.path),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      }
    }

    if (_fotoUrl != null && _fotoUrl!.isNotEmpty) {
      return Image.network(
        _fotoUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stackTrace) => _buildPlaceholder(orangePrimary, textSecondary),
      );
    }

    return _buildPlaceholder(orangePrimary, textSecondary);
  }

  Widget _buildPlaceholder(Color orangePrimary, Color textSecondary) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.photo_camera_rounded,
            color: orangePrimary,
            size: 42,
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Agregar foto\ndel producto',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF8A9099),
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputCard({
    required Color cardBg,
    required Color borderColor,
    required String label,
    required Color textPrimary,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(6),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

/// Dibuja un contorno punteado/discontinuo con esquinas redondeadas
class _DottedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double dashLength;
  final double gapLength;
  final double radius;

  _DottedBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.dashLength,
    required this.gapLength,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(radius),
    );

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();

    for (final metric in metrics) {
      double distance = 0.0;
      while (distance < metric.length) {
        final length = (distance + dashLength < metric.length)
            ? dashLength
            : metric.length - distance;
        final extractPath = metric.extractPath(distance, distance + length);
        canvas.drawPath(extractPath, paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DottedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dashLength != dashLength ||
        oldDelegate.gapLength != gapLength ||
        oldDelegate.radius != radius;
  }
}
