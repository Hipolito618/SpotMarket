import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../services/local_service.dart';
import 'agregar_menu_screen.dart';

/// Pantalla para registrar un "Nuevo Local" o modificar un local existente ("Editar Local"),
/// con gestión de foto principal, dirección, mapa, envíos, rango de precios y menú de productos.
class LocalFormScreen extends StatefulWidget {
  final Map<String, dynamic>? localExistente;

  /// Hook para pruebas unitarias de selección de imágenes
  @visibleForTesting
  static Future<XFile?> Function(ImageSource source)? mockPickImage;

  const LocalFormScreen({super.key, this.localExistente});

  @override
  State<LocalFormScreen> createState() => _LocalFormScreenState();
}

class _LocalFormScreenState extends State<LocalFormScreen> {
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _direccionController = TextEditingController();
  final TextEditingController _precioEnvioController = TextEditingController();

  final ImagePicker _picker = ImagePicker();
  XFile? _selectedPrincipalImage;
  String? _fotoPrincipalUrl;

  bool _haceEnvios = false;
  String _tipoPuesto = 'Puesto de comida';
  String _rangoPrecios = '\$\$ Moderado';
  LatLng _coordenadas = const LatLng(22.1565, -100.9855);

  List<Map<String, dynamic>> _menuItems = [];
  bool _isSaving = false;

  bool get _isEditing => widget.localExistente != null;

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
  }

  void _cargarDatosIniciales() {
    if (widget.localExistente != null) {
      final loc = widget.localExistente!;
      _nombreController.text = (loc['titulo'] ?? loc['nombre'] ?? '').toString();
      _direccionController.text = (loc['direccion'] ?? '').toString();
      _haceEnvios = loc['hace_envios'] == true;
      if (loc['precio_envio'] != null) {
        _precioEnvioController.text = loc['precio_envio'].toString();
      }
      if (loc['clave_categoria'] == 2 ||
          (loc['categoria'] is Map &&
              loc['categoria']['nombre']
                      ?.toString()
                      .toLowerCase()
                      .contains('bazar') ==
                  true)) {
        _tipoPuesto = 'Bazar';
      }
      _rangoPrecios = (loc['rango_precios'] ?? '\$\$ Moderado').toString();
      _fotoPrincipalUrl = loc['foto_url']?.toString();

      final lat = (loc['latitud'] as num?)?.toDouble();
      final lng = (loc['longitud'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        _coordenadas = LatLng(lat, lng);
      }

      final menuRaw = loc['producto_menu'] as List<dynamic>?;
      if (menuRaw != null) {
        _menuItems = menuRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    }
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _direccionController.dispose();
    _precioEnvioController.dispose();
    super.dispose();
  }

  Future<void> _pickPrincipalImage() async {
    try {
      XFile? image;
      if (LocalFormScreen.mockPickImage != null) {
        image = await LocalFormScreen.mockPickImage!(ImageSource.gallery);
      } else {
        image = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1200,
          imageQuality: 85,
        );
      }

      if (image != null && mounted) {
        setState(() {
          _selectedPrincipalImage = image;
          _fotoPrincipalUrl = null;
        });
      }
    } catch (e) {
      debugPrint('Error al seleccionar foto principal del local: $e');
    }
  }

  void _abrirSelectorMapa() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        LatLng tempCoords = _coordenadas;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final bg = isDark ? const Color(0xFF22201D) : Colors.white;
            final textCol = isDark ? Colors.white : const Color(0xFF1A1A1A);

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.75,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.withAlpha(100),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Ubicación del Local',
                          style: GoogleFonts.rubik(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: textCol,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _coordenadas = tempCoords;
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            'Confirmar',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFF05A24),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        FlutterMap(
                          options: MapOptions(
                            initialCenter: tempCoords,
                            initialZoom: 15.5,
                            onPositionChanged: (pos, hasGesture) {
                              if (hasGesture) {
                                setModalState(() {
                                  tempCoords = pos.center;
                                });
                              }
                            },
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.spotmarket.app',
                            ),
                          ],
                        ),
                        const Icon(
                          Icons.location_on,
                          color: Color(0xFFF05A24),
                          size: 40,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Arrastra el mapa para ubicar el pin en la posición exacta de tu local.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        color: Colors.grey[600],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _agregarProducto() async {
    final producto = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => const AgregarMenuScreen(),
      ),
    );

    if (producto != null && mounted) {
      setState(() {
        _menuItems.add(producto);
      });
    }
  }

  void _eliminarProducto(int index) {
    setState(() {
      _menuItems.removeAt(index);
    });
  }

  Future<void> _guardarLocal() async {
    if (_isSaving) return;

    final nombre = _nombreController.text.trim();
    final direccion = _direccionController.text.trim();

    if (nombre.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor ingresa el nombre del local.'),
          backgroundColor: Color(0xFFF05A24),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (direccion.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor ingresa la dirección de tu puesto o local.'),
          backgroundColor: Color(0xFFF05A24),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final localData = <String, dynamic>{
        'titulo': nombre,
        'direccion': direccion,
        'latitud': _coordenadas.latitude,
        'longitud': _coordenadas.longitude,
        'hace_envios': _haceEnvios,
        'precio_envio': _haceEnvios
            ? double.tryParse(_precioEnvioController.text.trim().replaceAll(',', '.'))
            : null,
        'rango_precios': _rangoPrecios,
        'tipo_puesto': _tipoPuesto,
        'clave_categoria': _tipoPuesto == 'Bazar' ? 2 : 1,
        'foto_file': _selectedPrincipalImage,
        'foto_url': _fotoPrincipalUrl,
      };

      final resultado = await LocalService.guardarLocal(
        localData: localData,
        menuItems: _menuItems,
        localExistente: widget.localExistente,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? '¡Datos del local actualizados exitosamente!'
                : '¡Local publicado exitosamente en spotMarket!',
          ),
          backgroundColor: const Color(0xFF1B7F4B),
          behavior: SnackBarBehavior.floating,
        ),
      );

      Navigator.pop(context, resultado);
    } catch (e) {
      debugPrint('Error al guardar local: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo guardar el local: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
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
          icon: Icon(Icons.chevron_left_rounded, size: 28, color: textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'SpotMarket',
              style: GoogleFonts.rubik(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: orangePrimary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _isEditing ? 'Editar Local' : 'Nuevo Local',
              style: GoogleFonts.rubik(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Contenedor superior con borde punteado: Agregar foto principal del local
              GestureDetector(
                onTap: _pickPrincipalImage,
                child: Container(
                  height: 150,
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 30 : 6),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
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
                      radius: 16,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF2A231E) : const Color(0xFFFFF6F2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _buildPrincipalImagePreview(orangePrimary, textSecondary),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),

              // Tarjeta: Nombre del local
              _buildCardContainer(
                cardBg: cardBg,
                borderColor: borderColor,
                label: 'Nombre del local',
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
                    hintText: 'Ej. Antojitos San Luis',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: textSecondary.withAlpha(160),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Sección: Tipo de puesto (Puesto de comida vs Bazar)
              Text(
                'Tipo de puesto',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildTipoPuestoCard(
                      titulo: 'Puesto de comida',
                      subtitulo: 'Antojitos, bebidas y comida',
                      icono: Icons.restaurant,
                      isSelected: _tipoPuesto == 'Puesto de comida',
                      isDark: isDark,
                      orangePrimary: orangePrimary,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () => setState(() => _tipoPuesto = 'Puesto de comida'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildTipoPuestoCard(
                      titulo: 'Bazar',
                      subtitulo: 'Ropa, accesorios y artículos',
                      icono: Icons.storefront_outlined,
                      isSelected: _tipoPuesto == 'Bazar',
                      isDark: isDark,
                      orangePrimary: orangePrimary,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () => setState(() => _tipoPuesto = 'Bazar'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Tarjeta: Dirección con botón "Mapa"
              _buildCardContainer(
                cardBg: cardBg,
                borderColor: borderColor,
                label: 'Dirección',
                textPrimary: textPrimary,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFF0F2F5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        color: textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _direccionController,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(vertical: 8),
                            hintText: 'Calle, número y colonia',
                            hintStyle: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              color: textSecondary.withAlpha(160),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: _abrirSelectorMapa,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          child: Text(
                            'Mapa',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: orangePrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Tarjeta con interruptor: ¿Realizas envíos a domicilio?
              Container(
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
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '🧑‍🦰',
                          style: TextStyle(fontSize: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '¿Realizas envíos a domicilio?',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        ),
                        Switch(
                          value: _haceEnvios,
                          activeThumbColor: Colors.white,
                          activeTrackColor: orangePrimary,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor: Colors.grey.withAlpha(80),
                          onChanged: (val) {
                            setState(() => _haceEnvios = val);
                          },
                        ),
                      ],
                    ),
                    if (_haceEnvios) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFF0F2F5),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '\$ MXN',
                              style: GoogleFonts.rubik(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _precioEnvioController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: textPrimary,
                                ),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                                  hintText: 'Precio de envío (Opcional)',
                                  hintStyle: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: textSecondary.withAlpha(160),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Opcional — deja vacío si es gratis o a convenir',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Selector: Rango de precios
              Text(
                'Rango de precios',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildPriceRangeChip(
                    label: '\$ Económico',
                    isSelected: _rangoPrecios == '\$ Económico',
                    orangePrimary: orangePrimary,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                  ),
                  const SizedBox(width: 10),
                  _buildPriceRangeChip(
                    label: '\$\$ Moderado',
                    isSelected: _rangoPrecios == '\$\$ Moderado',
                    orangePrimary: orangePrimary,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                  ),
                  const SizedBox(width: 10),
                  _buildPriceRangeChip(
                    label: '\$\$\$ Alto',
                    isSelected: _rangoPrecios == '\$\$\$ Alto',
                    orangePrimary: orangePrimary,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Sección: Menú del local
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Menú del local',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _agregarProducto,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Agregar producto al menú'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: orangePrimary,
                      side: const BorderSide(color: orangePrimary, width: 1.2),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Lista de productos agregados
              if (_menuItems.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor, width: 0.8),
                  ),
                  child: Center(
                    child: Text(
                      'Aún no has agregado productos al menú.\nToca "+ Agregar producto al menú" para comenzar.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                )
              else
                ..._menuItems.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  return _buildMenuItemRow(
                    index: idx,
                    item: item,
                    cardBg: cardBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    orangePrimary: orangePrimary,
                    textSecondary: textSecondary,
                  );
                }),

              const SizedBox(height: 32),

              // Botón inferior fijo redondeado en naranja (#F05A24)
              ElevatedButton(
                onPressed: _isSaving ? null : _guardarLocal,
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
                child: _isSaving
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Text(
                        _isEditing ? 'Guardar cambios' : 'Publicar Local',
                        style: GoogleFonts.rubik(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTipoPuestoCard({
    required String titulo,
    required String subtitulo,
    required IconData icono,
    required bool isSelected,
    required bool isDark,
    required Color orangePrimary,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback onTap,
  }) {
    final cardBg = isSelected
        ? (isDark ? const Color(0xFF2E241E) : const Color(0xFFFFF3EE))
        : (isDark ? const Color(0xFF22201D) : const Color(0xFFF4F5F7));

    final cardBorder = isSelected
        ? const Color(0xFFF05A24)
        : (isDark ? const Color(0xFF3A3631) : const Color(0xFFE5E7EB));

    final iconBg = isSelected
        ? (isDark ? const Color(0xFF3E2F26) : const Color(0xFFFFE4D6))
        : (isDark ? const Color(0xFF2D2A26) : const Color(0xFFE5E7EB));

    final iconColor = isSelected
        ? const Color(0xFFF05A24)
        : (isDark ? const Color(0xFFA8A39A) : const Color(0xFF6B7280));

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: cardBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icono,
                    color: iconColor,
                    size: 20,
                  ),
                ),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? orangePrimary : Colors.transparent,
                    border: isSelected
                        ? null
                        : Border.all(
                            color: isDark ? const Color(0xFF5A554E) : const Color(0xFFD1D5DB),
                            width: 1.5,
                          ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check,
                          size: 13,
                          color: Colors.white,
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              titulo,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitulo,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textSecondary,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceRangeChip({
    required String label,
    required bool isSelected,
    required Color orangePrimary,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
  }) {
    final unselectedBorder = Theme.of(context).brightness == Brightness.dark
        ? borderColor
        : const Color(0xFFE5E7EB);
    final unselectedText = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFA8A39A)
        : const Color(0xFF6B7280);

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _rangoPrecios = label);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? orangePrimary : cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? orangePrimary : unselectedBorder,
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? Colors.white : unselectedText,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuItemRow({
    required int index,
    required Map<String, dynamic> item,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color orangePrimary,
    required Color textSecondary,
  }) {
    final nombre = (item['nombre'] ?? 'Producto').toString();
    final precio = (item['precio'] is num) ? (item['precio'] as num).toDouble() : (double.tryParse(item['precio']?.toString() ?? '0') ?? 0.0);
    final fotoPath = item['foto_path']?.toString();
    final fotoUrl = item['foto_url']?.toString();

    Widget imageWidget;
    if (fotoPath != null && fotoPath.isNotEmpty && !fotoPath.startsWith('http')) {
      imageWidget = Image.file(
        File(fotoPath),
        fit: BoxFit.cover,
        width: 48,
        height: 48,
        errorBuilder: (context, error, stackTrace) => _buildItemPlaceholder(orangePrimary),
      );
    } else if (fotoUrl != null && fotoUrl.isNotEmpty) {
      imageWidget = Image.network(
        fotoUrl,
        fit: BoxFit.cover,
        width: 48,
        height: 48,
        errorBuilder: (context, error, stackTrace) => _buildItemPlaceholder(orangePrimary),
      );
    } else {
      imageWidget = _buildItemPlaceholder(orangePrimary);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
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
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: imageWidget,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombre,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if ((item['descripcion'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    (item['descripcion'] ?? '').toString(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '\$${precio.toStringAsFixed(0)} MXN',
            style: GoogleFonts.rubik(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: orangePrimary,
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: textSecondary.withAlpha(180),
            ),
            onPressed: () => _eliminarProducto(index),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }

  Widget _buildItemPlaceholder(Color orangePrimary) {
    return Container(
      width: 48,
      height: 48,
      color: orangePrimary.withAlpha(20),
      child: Icon(Icons.fastfood_rounded, color: orangePrimary, size: 22),
    );
  }

  Widget _buildPrincipalImagePreview(Color orangePrimary, Color textSecondary) {
    if (_selectedPrincipalImage != null) {
      if (kIsWeb || _selectedPrincipalImage!.path.startsWith('http')) {
        return Image.network(
          _selectedPrincipalImage!.path,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      } else {
        return Image.file(
          File(_selectedPrincipalImage!.path),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        );
      }
    }

    if (_fotoPrincipalUrl != null && _fotoPrincipalUrl!.isNotEmpty) {
      return Image.network(
        _fotoPrincipalUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (context, error, stackTrace) => _buildPrincipalPlaceholder(orangePrimary, textSecondary),
      );
    }

    return _buildPrincipalPlaceholder(orangePrimary, textSecondary);
  }

  Widget _buildPrincipalPlaceholder(Color orangePrimary, Color textSecondary) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.photo_camera_rounded,
            color: orangePrimary,
            size: 38,
          ),
          const SizedBox(height: 8),
          Text(
            'Agregar foto principal del local',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF8A9099),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardContainer({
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
          const SizedBox(height: 4),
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
