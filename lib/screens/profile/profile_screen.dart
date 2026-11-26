import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/controllers/business_mode_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../services/local_cache.dart';
import '../../services/local_service.dart';
import '../../services/rating_service.dart';
import '../../services/spot_service.dart';
import '../../services/user_service.dart';
import '../auth/login_screen.dart';
import '../admin/panel_moderacion_screen.dart';
import '../business/local_form_screen.dart';
import '../spots/add_spot_screen.dart';
import 'editar_perfil_screen.dart';
import '../../widgets/app_bottom_nav_bar.dart';

/// Pantalla de perfil de usuario ('ProfileScreen') para spotMarket conectada a Supabase
class ProfileScreen extends StatefulWidget {
  /// Hook para pruebas unitarias de selección de foto de perfil
  @visibleForTesting
  static Future<XFile?> Function(ImageSource source)? mockPickProfileImage;

  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Estados de carga y error para la consulta de Supabase
  bool _isLoading = true;
  bool _isUploadingProfilePhoto = false;
  String? _errorMessage;

  // Datos dinámicos del perfil y publicaciones del usuario
  UserProfileData? _profile;
  RatingSummary? _ratingSummary;
  bool _ratingSummaryFailed = false;
  List<RatingReview> _ratingReviews = [];
  List<Map<String, dynamic>> _userSpots = [];
  Map<String, dynamic>? _localPuesto;

  @override
  void initState() {
    super.initState();
    _cargarDatos();
  }

  /// Consulta en paralelo el perfil de usuario y sus spots en Supabase
  Future<void> _cargarDatos() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fullData = await UserService.obtenerDatosCompletos();
      RatingSummary? ratingSummary;
      List<RatingReview> ratingReviews = [];
      var ratingSummaryFailed = false;
      try {
        ratingReviews = await RatingService.getSellerReviews(
          fullData.perfil.id,
        );
        ratingSummary = RatingSummary.fromRatings(
          ratingReviews.map((review) => review.rating),
        );
      } catch (error) {
        debugPrint('No se pudieron cargar las calificaciones: $error');
        ratingSummaryFailed = true;
      }

      Map<String, dynamic>? localPuesto;
      try {
        localPuesto = await LocalService.obtenerLocalUsuario(fullData.perfil.id);
        if (localPuesto != null) {
          BusinessModeController.instance.setPuestoActivo(localPuesto);
        }
      } catch (error) {
        debugPrint('Nota al consultar local del usuario: $error');
      }

      if (!mounted) return;

      setState(() {
        _profile = fullData.perfil;
        _ratingSummary = ratingSummary;
        _ratingSummaryFailed = ratingSummaryFailed;
        _ratingReviews = ratingReviews;
        _userSpots = fullData.spots;
        _localPuesto = localPuesto;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error al cargar datos del perfil desde Supabase: $e');
      if (!mounted) return;

      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('sesion_activa') == true || prefs.getString('user_name') != null) {
          final perfilOffline = await UserService.obtenerPerfil();
          final spotsOffline = await LocalCache.leerSpotsPropios();
          setState(() {
            _profile = perfilOffline;
            _userSpots = spotsOffline;
            _isLoading = false;
            _errorMessage = null;
          });
          return;
        }
      } catch (cacheErr) {
        debugPrint('Error al leer caché local en profile: $cacheErr');
      }

      setState(() {
        _errorMessage = 'No se pudo cargar la información del perfil.';
        _isLoading = false;
      });
    }
  }

  /// Permite seleccionar, subir al bucket 'locales' y actualizar la foto de perfil del usuario en Supabase
  Future<void> _cambiarFotoPerfil() async {
    if (_isUploadingProfilePhoto) return;

    try {
      XFile? image;
      if (ProfileScreen.mockPickProfileImage != null) {
        image = await ProfileScreen.mockPickProfileImage!(ImageSource.gallery);
      } else {
        image = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
        );
      }

      if (image == null || !mounted) return;

      setState(() {
        _isUploadingProfilePhoto = true;
      });

      String publicUrl;
      final currentUser = SpotService.isSupabaseInitialized
          ? Supabase.instance.client.auth.currentUser
          : null;

      if (SpotService.isSupabaseInitialized && currentUser != null) {
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final extension = image.name.contains('.')
            ? image.name.split('.').last.toLowerCase()
            : 'jpg';
        final fileName = 'perfiles/${currentUser.id}_$timestamp.$extension';

        final bytes = await image.readAsBytes();
        await Supabase.instance.client.storage.from('locales').uploadBinary(
          fileName,
          bytes,
          fileOptions: FileOptions(
            contentType: 'image/$extension',
            upsert: true,
          ),
        );

        publicUrl = Supabase.instance.client.storage
            .from('locales')
            .getPublicUrl(fileName);

        await Supabase.instance.client
            .from('usuario')
            .update({'foto_perfil': publicUrl})
            .eq('clave_usuario', currentUser.id);
      } else {
        // En modo pruebas o sin conexión a Supabase
        publicUrl = image.path;
      }

      if (!mounted) return;

      setState(() {
        if (_profile != null) {
          _profile = UserProfileData(
            id: _profile!.id,
            nombre: _profile!.nombre,
            correo: _profile!.correo,
            fotoPerfil: publicUrl,
            rolNombre: _profile!.rolNombre,
            reputacion: _profile!.reputacion,
            fechaRegistro: _profile!.fechaRegistro,
          );
        }
        _isUploadingProfilePhoto = false;
      });

      if (_profile != null) {
        try {
          await LocalCache.guardarPerfil({
            'id': _profile!.id,
            'nombre': _profile!.nombre,
            'correo': _profile!.correo,
            'fotoPerfil': publicUrl,
            'rolNombre': _profile!.rolNombre,
            'reputacion': _profile!.reputacion,
            'fechaRegistro': _profile!.fechaRegistro.toIso8601String(),
          });
        } catch (_) {}
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Foto de perfil actualizada exitosamente!'),
          backgroundColor: Color(0xFF1B7F4B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('Error al cambiar foto de perfil: $e');
      if (!mounted) return;
      setState(() {
        _isUploadingProfilePhoto = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo actualizar la foto de perfil: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Cierra la sesión activa en Supabase Auth y redirige a LoginScreen
  Future<void> _handleSignOut({bool showConfirmation = true}) async {
    if (showConfirmation) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            '¿Cerrar sesión?',
            style: GoogleFonts.rubik(fontWeight: FontWeight.bold),
          ),
          content: Text(
            '¿Estás seguro de que deseas salir de tu cuenta de spotMarket?',
            style: GoogleFonts.plusJakartaSans(),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Cerrar sesión',
                style: TextStyle(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );

      if (confirm != true) return;
    }

    try {
      await UserService.cerrarSesion();
    } catch (e) {
      debugPrint('Nota al cerrar sesión: $e');
    }

    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// Obtiene las iniciales del nombre para el avatar de respaldo
  String _getInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'U';
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  /// Extrae la URL de foto de portada desde la lista de fotos del spot o la columna directa foto_url
  String? _getSpotCoverPhoto(dynamic fotosRaw, [dynamic spotFotoUrl]) {
    final direct = spotFotoUrl?.toString();
    if (direct != null && direct.isNotEmpty && direct.startsWith('http')) {
      return direct;
    }

    if (fotosRaw == null || fotosRaw is! List || fotosRaw.isEmpty) {
      if (direct != null && direct.isNotEmpty) return direct;
      return null;
    }

    // 1. Buscar aquella con es_portada == true
    for (final f in fotosRaw) {
      if (f is Map && (f['es_portada'] == true || f['Es_portada'] == true)) {
        final url = (f['url_foto'] ?? f['Url_foto'])?.toString();
        if (url != null && url.isNotEmpty) return url;
      }
    }

    // 2. Fallback a la primera URL disponible
    final first = fotosRaw.first;
    if (first is Map) {
      final url = (first['url_foto'] ?? first['Url_foto'])?.toString();
      if (url != null && url.isNotEmpty) return url;
    }

    return direct;
  }

  /// Formatea el precio del spot amigablemente
  String _formatPrice(dynamic rawPrice) {
    if (rawPrice == null) return '\$0';
    if (rawPrice is num) {
      return rawPrice % 1 == 0
          ? '\$${rawPrice.toInt()}'
          : '\$${rawPrice.toStringAsFixed(2)}';
    }
    final str = rawPrice.toString().trim();
    if (str.startsWith('\$')) return str;
    return '\$$str';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Paleta de colores cálida y adaptativa
    final scaffoldBg = isDark
        ? AppColors.darkScaffold
        : const Color(0xFFF8F6F2);
    final cardBg = isDark ? AppColors.darkSurface : Colors.white;
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1A1A1A);
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : const Color(0xFF757575);
    final borderColor = isDark
        ? const Color(0xFF33302B)
        : const Color(0xFFEBE6DC);
    const primaryColor = Color(0xFFF05A24);

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                      strokeWidth: 2.8,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Cargando perfil...',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            : _errorMessage != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Colors.redAccent.withAlpha(200),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _cargarDatos,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Reintentar'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : RefreshIndicator(
                onRefresh: _cargarDatos,
                color: primaryColor,
                backgroundColor: cardBg,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  child: Column(
                    children: [
                      // 1. CABECERA SUPERIOR
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'spotMarket',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFF8E8E93)
                                    : const Color(0xFF9E9E9E),
                                letterSpacing: 0.2,
                              ),
                            ),
                            Text(
                              BusinessModeController.instance.esModoPuesto
                                  ? 'Perfil de Puesto'
                                  : 'My Profile',
                              style: GoogleFonts.rubik(
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(
                                    Icons.logout_rounded,
                                    color: textSecondary,
                                    size: 22,
                                  ),
                                  tooltip: 'Cerrar sesión',
                                  onPressed: () =>
                                      _handleSignOut(showConfirmation: true),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                                const SizedBox(width: 12),
                                IconButton(
                                  icon: Icon(
                                    Icons.settings_outlined,
                                    color: textPrimary,
                                    size: 24,
                                  ),
                                  tooltip: 'Configuración',
                                  onPressed: () async {
                                    final actualizado =
                                        await Navigator.push<bool>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => EditarPerfilScreen(
                                          perfilInicial: _profile,
                                        ),
                                      ),
                                    );
                                    if (actualizado == true && mounted) {
                                      await _cargarDatos();
                                    }
                                  },
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      if (BusinessModeController.instance.esModoPuesto) ...[
                        _buildBusinessProfileBody(
                          puesto: _localPuesto ??
                              BusinessModeController.instance.puestoActivo ??
                              {},
                          cardBg: cardBg,
                          borderColor: borderColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                          primaryColor: primaryColor,
                          isDark: isDark,
                        ),
                      ] else ...[
                        const SizedBox(height: 8),

                        // 2. TARJETA DE IDENTIDAD DEL USUARIO (AVATAR, NOMBRE, CORREO, ROL)
                        _buildUserIdentitySection(
                          isDark: isDark,
                          primaryColor: primaryColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),

                      const SizedBox(height: 22),

                      // 3. TARJETA DE ESTADÍSTICAS (RATING, ACTIVE SPOTS, MEMBER SINCE)
                      _buildStatsCard(
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        isDark: isDark,
                      ),

                      const SizedBox(height: 26),

                      _buildReviewsSection(
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        isDark: isDark,
                      ),

                      const SizedBox(height: 26),

                      // 4. SECCIÓN "MY LISTINGS" (SPOTS DEL USUARIO)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'My Listings',
                              style: GoogleFonts.rubik(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Total de publicaciones: ${_userSpots.length}',
                                    ),
                                    backgroundColor: primaryColor,
                                    behavior: SnackBarBehavior.floating,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  'See All',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: primaryColor,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Carrusel horizontal o Empty State
                      _buildListingsSection(
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        isDark: isDark,
                        primaryColor: primaryColor,
                      ),

                      const SizedBox(height: 26),

                      // 5. MENÚ DE CONFIGURACIÓN Y ACCIONES DE CUENTA
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          children: [
                            _buildSettingsTile(
                              icon: Icons.person_outline,
                              title: 'Edit Profile',
                              cardBg: cardBg,
                              borderColor: borderColor,
                              textPrimary: textPrimary,
                              isDark: isDark,
                              onTap: () async {
                                final actualizado =
                                    await Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EditarPerfilScreen(
                                      perfilInicial: _profile,
                                    ),
                                  ),
                                );
                                if (actualizado == true && mounted) {
                                  await _cargarDatos();
                                }
                              },
                            ),
                            const SizedBox(height: 10),
                            () {
                              final esPuesto = BusinessModeController.instance.esModoPuesto;
                              final businessTitle = _localPuesto == null
                                  ? 'Poner un puesto'
                                  : (esPuesto ? 'Volver a perfil personal' : 'Cambiar a perfil de puesto');
                              final businessIcon = _localPuesto == null
                                  ? Icons.storefront_outlined
                                  : (esPuesto ? Icons.person_outline_rounded : Icons.storefront_rounded);

                              return _buildSettingsTile(
                                icon: businessIcon,
                                title: businessTitle,
                                cardBg: cardBg,
                                borderColor: borderColor,
                                textPrimary: textPrimary,
                                isDark: isDark,
                                onTap: () async {
                                  if (_localPuesto == null) {
                                    final nuevo = await Navigator.push<Map<String, dynamic>>(
                                      context,
                                      MaterialPageRoute(builder: (_) => const LocalFormScreen()),
                                    );
                                    if (nuevo != null) {
                                      await _cargarDatos();
                                    }
                                  } else {
                                    setState(() {
                                      BusinessModeController.instance.alternarModo();
                                    });
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          BusinessModeController.instance.esModoPuesto
                                              ? 'Has cambiado al Perfil de Puesto.'
                                              : 'Has vuelto a tu Perfil Personal.',
                                        ),
                                        backgroundColor: primaryColor,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                      ),
                                    );
                                  }
                                },
                              );
                            }(),

                            if (_profile?.esAdmin == true) ...[
                              const SizedBox(height: 10),
                              _buildSettingsTile(
                                icon: Icons.shield_outlined,
                                title: 'Panel de moderación',
                                cardBg: cardBg,
                                borderColor: borderColor,
                                textPrimary: textPrimary,
                                iconColor: const Color(0xFFD81B60),
                                isDark: isDark,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PanelModeracionScreen(
                                        usuarioActual: _profile,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],

                            const SizedBox(height: 10),
                            _buildSettingsTile(
                              icon: Icons.logout_rounded,
                              title: 'Cerrar sesión',
                              cardBg: cardBg,
                              borderColor: borderColor,
                              textPrimary: Colors.redAccent,
                              iconColor: Colors.redAccent,
                              isDark: isDark,
                              onTap: () =>
                                  _handleSignOut(showConfirmation: true),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 30),
                    ],
                  ],
                  ),
                ),
              ),
      ),

      // 6. BARRA DE NAVEGACIÓN INFERIOR UNIFICADA
      bottomNavigationBar: AppBottomNavBar(
        currentIndex: 2,
        onSpotAdded: (_) => _cargarDatos(),
      ),
    );
  }

  /// Sección de identidad: Avatar centrado, nombre, correo y badge de rol dinámico
  Widget _buildUserIdentitySection({
    required bool isDark,
    required Color primaryColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final nombre = _profile?.nombre ?? 'Gerardo Hipólito';
    final correo = _profile?.correo ?? 'gerardo.h@spotmarket.com';
    final rolNombre = _profile?.rolNombre ?? 'Vecino';
    final fotoUrl = _profile?.fotoPerfil;
    final initials = _getInitials(nombre);

    return Center(
      child: Column(
        children: [
          // Avatar interactivo con NetworkImage o Iniciales y badge de cámara
          GestureDetector(
            onTap: _isUploadingProfilePhoto ? null : _cambiarFotoPerfil,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? const Color(0xFF3A3631) : Colors.white,
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 40 : 15),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        (fotoUrl != null && fotoUrl.isNotEmpty)
                            ? Image.network(
                                fotoUrl,
                                fit: BoxFit.cover,
                                width: 90,
                                height: 90,
                                errorBuilder: (context, error, stackTrace) =>
                                    _buildInitialsContainer(
                                  initials,
                                  primaryColor,
                                  isDark,
                                ),
                              )
                            : _buildInitialsContainer(initials, primaryColor, isDark),
                        if (_isUploadingProfilePhoto)
                          Container(
                            color: Colors.black.withAlpha(140),
                            child: const Center(
                              child: SizedBox(
                                width: 26,
                                height: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  valueColor:
                                      AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                // Badge circular naranja de cámara en la esquina inferior derecha
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: GestureDetector(
                    onTap: _isUploadingProfilePhoto ? null : _cambiarFotoPerfil,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? AppColors.darkScaffold : Colors.white,
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(25),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.camera_alt,
                        color: Colors.white,
                        size: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Nombre de usuario
          Text(
            nombre,
            style: GoogleFonts.rubik(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),

          const SizedBox(height: 4),

          // Correo electrónico
          Text(
            correo,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: textSecondary,
            ),
          ),

          const SizedBox(height: 12),

          // Badge de rol dinámico
          _buildRoleBadge(rolNombre, isDark),
        ],
      ),
    );
  }

  /// Contenedor de iniciales para el avatar
  Widget _buildInitialsContainer(
    String initials,
    Color primaryColor,
    bool isDark,
  ) {
    return Container(
      width: 90,
      height: 90,
      color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFEDE9E3),
      child: Center(
        child: Text(
          initials,
          style: GoogleFonts.rubik(
            fontSize: 28,
            fontWeight: FontWeight.bold,
            color: primaryColor,
          ),
        ),
      ),
    );
  }

  /// Badge dinámico según el Rol ("Vecino", "Local" o "Administrador")
  Widget _buildRoleBadge(String roleName, bool isDark) {
    final roleLower = roleName.toLowerCase();

    Color bgColor;
    Color borderColor;
    Color textColor;

    if (roleLower.contains('admin')) {
      bgColor = isDark ? const Color(0xFF331626) : const Color(0xFFFCE4EC);
      borderColor = isDark ? const Color(0xFF6B1D48) : const Color(0xFFF8BBD0);
      textColor = isDark ? const Color(0xFFF48FB1) : const Color(0xFFD81B60);
    } else if (roleLower.contains('local') ||
        roleLower.contains('comercio') ||
        roleLower.contains('negocio') ||
        roleLower.contains('vendedor') ||
        roleLower.contains('puesto')) {
      bgColor = isDark ? const Color(0xFF143021) : const Color(0xFFE8F5E9);
      borderColor = isDark ? const Color(0xFF1B5E20) : const Color(0xFFC8E6C9);
      textColor = isDark ? const Color(0xFF81C784) : const Color(0xFF1B7F4B);
    } else {
      // Por defecto: Vecino
      bgColor = isDark ? const Color(0xFF382512) : const Color(0xFFFDEBD0);
      borderColor = isDark ? const Color(0xFF5E3A1A) : const Color(0xFFF8D7B0);
      textColor = isDark ? const Color(0xFFFF9E43) : const Color(0xFFD35400);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Text(
        roleName,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildReviewsSection({
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final mutedColor = isDark
        ? AppColors.darkTextSecondary
        : const Color(0xFF9E9E9E);
    final starColor = isDark
        ? const Color(0xFFFFC107)
        : const Color(0xFFF0A500);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Calificaciones recibidas',
            style: GoogleFonts.rubik(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          if (_ratingSummaryFailed)
            Text(
              'No se pudieron cargar las calificaciones.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: textSecondary,
              ),
            )
          else if (_ratingReviews.isEmpty)
            Text(
              'Aún no tienes calificaciones.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: textSecondary,
              ),
            )
          else
            ..._ratingReviews.map((review) {
              final date = review.date?.toLocal();
              final dateLabel = date == null
                  ? ''
                  : '${date.day.toString().padLeft(2, '0')}/'
                        '${date.month.toString().padLeft(2, '0')}/'
                        '${date.year}';

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RatingBarIndicator(
                          rating: review.rating.toDouble(),
                          itemCount: 5,
                          itemSize: 17,
                          itemBuilder: (_, _) =>
                              Icon(Icons.star, color: starColor),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${review.rating}/5',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        const Spacer(),
                        if (dateLabel.isNotEmpty)
                          Text(
                            dateLabel,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              color: mutedColor,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${review.buyerName} · ${review.spotTitle}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      review.comment?.trim().isNotEmpty == true
                          ? review.comment!
                          : 'Sin comentario',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: textPrimary,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  /// Tarjeta con las 3 métricas principales: Rating, Active Spots y Member Since
  Widget _buildStatsCard({
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final ratingValue = _ratingSummary?.average ?? 0;
    final ratingText = _ratingSummary == null || _ratingSummary!.count == 0
        ? _ratingSummaryFailed
              ? 'No disponible'
              : '—'
        : ratingValue.toStringAsFixed(1);
    final activeCount = _userSpots
        .where((s) => (s['activo'] ?? s['Activo']) == true)
        .length;
    final memberYear = _profile != null
        ? _profile!.fechaRegistro.year.toString()
        : '2026';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 30 : 10),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Columna a: Calificación con RatingBarIndicator
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ratingText,
                      style: GoogleFonts.rubik(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    RatingBarIndicator(
                      rating: ratingValue,
                      itemCount: 1,
                      itemSize: 16,
                      itemBuilder: (context, _) => Icon(
                        Icons.star,
                        color: isDark ? const Color(0xFFFFC107) : Colors.black,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Rating',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
                Text(
                  _ratingSummaryFailed
                      ? 'No disponible'
                      : _ratingSummary == null || _ratingSummary!.count == 0
                      ? 'Sin reseñas'
                      : '${_ratingSummary!.count} reseñas',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Divisor vertical 1
          Container(
            height: 36,
            width: 1,
            color: isDark ? const Color(0xFF3A3631) : const Color(0xFFEEEEEE),
          ),

          // Columna b: Spots activos dinámicos
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  activeCount.toString(),
                  style: GoogleFonts.rubik(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Active Spots',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),

          // Divisor vertical 2
          Container(
            height: 36,
            width: 1,
            color: isDark ? const Color(0xFF3A3631) : const Color(0xFFEEEEEE),
          ),

          // Columna c: Año de registro (Member since)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  memberYear,
                  style: GoogleFonts.rubik(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Member since',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Identificador del spot sin importar el formato de columna devuelto por Supabase
  dynamic _spotId(Map<String, dynamic> spot) =>
      spot['clave_spot'] ?? spot['Clave_spot'] ?? spot['id'];

  void _mostrarMensaje(String texto) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Solicita confirmación y elimina la publicación. Devuelve `true` si se eliminó.
  Future<bool> _confirmarEliminacion(Map<String, dynamic> spot) async {
    final titulo = (spot['Titulo'] ?? spot['titulo'] ?? 'esta publicación')
        .toString();

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          '¿Eliminar publicación?',
          style: GoogleFonts.rubik(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Se eliminará "$titulo" del mapa. Esta acción no se puede deshacer.',
          style: GoogleFonts.plusJakartaSans(),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Eliminar',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return false;

    final id = _spotId(spot).toString();
    final restantes = _userSpots
        .where((s) => _spotId(s).toString() != id)
        .toList();
    final error = await UserService.eliminarSpot(_spotId(spot), restantes);
    if (error != null) {
      if (mounted) _mostrarMensaje(error);
      return false;
    }

    final esLocal = spot['es_local'] ?? spot['Es_local'];
    if (esLocal == true && mounted) {
      if (_localPuesto != null && _spotId(_localPuesto!).toString() == id) {
        setState(() {
          _localPuesto = null;
          BusinessModeController.instance.setPuestoActivo(null);
          BusinessModeController.instance.setModoPuesto(false);
        });
        if (SpotService.isSupabaseInitialized &&
            SpotService.client.auth.currentUser != null) {
          await UserService.sincronizarRolVendedor(
            usuarioId: SpotService.client.auth.currentUser!.id,
            tienePuesto: false,
          );
        }
      }
    }

    return true;
  }

  /// Quita el elemento de la lista una vez descartado con el gesto de deslizar.
  void _quitarDeLista(Map<String, dynamic> spot) {
    final id = _spotId(spot).toString();
    setState(() {
      _userSpots = _userSpots
          .where((s) => _spotId(s).toString() != id)
          .toList();
      final esLocal = spot['es_local'] ?? spot['Es_local'];
      if (esLocal == true &&
          _localPuesto != null &&
          _spotId(_localPuesto!).toString() == id) {
        _localPuesto = null;
        BusinessModeController.instance.setPuestoActivo(null);
        BusinessModeController.instance.setModoPuesto(false);
      }
    });
    _mostrarMensaje('Publicación eliminada.');
  }

  /// Sección de listings: lista de publicaciones (deslizar para eliminar) o estado vacío
  Widget _buildListingsSection({
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
    required Color primaryColor,
  }) {
    final misSpots = _userSpots;

    if (misSpots.isEmpty) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(isDark ? 25 : 8),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(
              Icons.storefront_outlined,
              size: 40,
              color: isDark ? const Color(0xFF8E8E93) : const Color(0xFFBDBDBD),
            ),
            const SizedBox(height: 10),
            Text(
              'Aún no tienes publicaciones en el mapa',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Publica tus productos, ropa de bazar o antojitos en tu colonia',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () async {
                final nuevoSpot = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddSpotScreen()),
                );
                if (nuevoSpot != null) {
                  _cargarDatos();
                }
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Crear publicación'),
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Desliza hacia la izquierda o presiona el ícono para eliminar',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          for (final spot in misSpots)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Dismissible(
                key: ValueKey('spot_${_spotId(spot)}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  decoration: BoxDecoration(
                    color: Colors.redAccent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Eliminar',
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                      ),
                    ],
                  ),
                ),
                confirmDismiss: (_) => _confirmarEliminacion(spot),
                onDismissed: (_) => _quitarDeLista(spot),
                child: _buildListingTile(
                  title: (spot['Titulo'] ?? spot['titulo'] ?? 'Publicación')
                      .toString(),
                  price: _formatPrice(spot['Precio'] ?? spot['precio']),
                  imageUrl: (spot['foto_url'] ?? spot['Foto_url'])?.toString() ??
                      _getSpotCoverPhoto(
                        spot['foto_spot'] ?? spot['Foto_spot'],
                        spot['foto_url'] ?? spot['Foto_url'],
                      ),
                  activo: (spot['activo'] ?? spot['Activo']) == true,
                  esLocal: (spot['es_local'] ?? spot['Es_local']) == true,
                  onDelete: () async {
                    final borrado = await _confirmarEliminacion(spot);
                    if (borrado && mounted) {
                      _quitarDeLista(spot);
                    }
                  },
                  cardBg: cardBg,
                  borderColor: borderColor,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  isDark: isDark,
                  primaryColor: primaryColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Elemento de la lista de publicaciones del usuario
  Widget _buildListingTile({
    required String title,
    required String price,
    required String? imageUrl,
    required bool activo,
    required bool esLocal,
    required VoidCallback onDelete,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
    required Color primaryColor,
  }) {
    final placeholder = Container(
      color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFEDE9E3),
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: textPrimary.withAlpha(120),
          size: 26,
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 30 : 10),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 72,
              height: 72,
              child: (imageUrl != null && imageUrl.isNotEmpty)
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) return child;
                        return Container(
                          color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFEDE9E3),
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                value: loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                        loadingProgress.expectedTotalBytes!
                                    : null,
                                valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
                              ),
                            ),
                          ),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) => placeholder,
                    )
                  : placeholder,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.rubik(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  price,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      activo ? 'Activo' : 'Inactivo',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: activo ? const Color(0xFF1B7F4B) : textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: esLocal
                            ? (isDark ? const Color(0xFF143021) : const Color(0xFFE8F5E9))
                            : (isDark ? const Color(0xFF2A2015) : const Color(0xFFFFF3E0)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        esLocal ? 'Puesto' : 'Reventa',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: esLocal
                              ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B7F4B))
                              : primaryColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              color: isDark ? Colors.red.shade300 : Colors.redAccent,
              size: 22,
            ),
            tooltip: 'Eliminar spot',
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }

  /// Vista completa del Perfil de Puesto Comercial cuando esModoPuesto == true
  Widget _buildBusinessProfileBody({
    required Map<String, dynamic> puesto,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color primaryColor,
    required bool isDark,
  }) {
    final titulo = (puesto['titulo'] ?? puesto['nombre'] ?? 'Mi Puesto').toString();
    final direccion = (puesto['direccion'] ?? 'Dirección disponible en colonia').toString();
    final fotoUrl = puesto['foto_url']?.toString();
    final haceEnvios = puesto['hace_envios'] == true;
    final precioEnvio = puesto['precio_envio']?.toString();
    final rangoPrecios = (puesto['rango_precios'] ?? '\$\$ Moderado').toString();
    final menuList = (puesto['producto_menu'] as List<dynamic>?) ?? [];
    final totalProductos = menuList.length;

    return Column(
      children: [
        const SizedBox(height: 12),

        // 1. CABECERA COMERCIAL (FOTO PRINCIPAL, NOMBRE, DIRECCIÓN, BADGE)
        Center(
          child: Column(
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  color: primaryColor.withAlpha(20),
                  border: Border.all(
                    color: primaryColor.withAlpha(140),
                    width: 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primaryColor.withAlpha(isDark ? 35 : 18),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(19),
                  child: (fotoUrl != null && fotoUrl.isNotEmpty)
                      ? Image.network(
                          fotoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.store_mall_directory_rounded,
                            size: 46,
                            color: primaryColor,
                          ),
                        )
                      : Icon(
                          Icons.storefront_rounded,
                          size: 46,
                          color: primaryColor,
                        ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  titulo,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.rubik(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.location_on_outlined, size: 16, color: primaryColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        direccion,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: textSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: primaryColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: primaryColor.withAlpha(90), width: 1),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.storefront_rounded, size: 14, color: primaryColor),
                    const SizedBox(width: 6),
                    Text(
                      'PUESTO ACTIVO',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // 2. INDICADORES DE SERVICIO (ENVÍOS Y RANGO DE PRECIOS)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(isDark ? 28 : 8),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (haceEnvios ? const Color(0xFF1B7F4B) : primaryColor).withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        haceEnvios ? Icons.delivery_dining_rounded : Icons.storefront_outlined,
                        size: 20,
                        color: haceEnvios ? const Color(0xFF1B7F4B) : primaryColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            haceEnvios ? 'Envíos a domicilio disponibles' : 'Solo entrega en el puesto',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            haceEnvios
                                ? (precioEnvio != null && precioEnvio.isNotEmpty
                                    ? 'Costo de envío: \$$precioEnvio MXN'
                                    : 'Envío gratis o a convenir')
                                : 'Visita el puesto para consumir o recoger',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: borderColor, height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.payments_outlined,
                        size: 20,
                        color: primaryColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Rango de precios',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rangoPrecios,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 22),

        // 3. SECCIÓN: MENÚ DEL PUESTO
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Menú del local',
                style: GoogleFonts.rubik(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: primaryColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  totalProductos == 1
                      ? '1 producto en el menú'
                      : '$totalProductos productos en el menú',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Lista de platillos
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: menuList.isEmpty
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.restaurant_menu_rounded, size: 36, color: textSecondary),
                      const SizedBox(height: 10),
                      Text(
                        'Aún no tienes productos en el menú',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Edita tu puesto para registrar los platillos o artículos que ofreces.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    for (final item in menuList) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 0.9),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withAlpha(isDark ? 25 : 8),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 62,
                                height: 62,
                                color: primaryColor.withAlpha(15),
                                child: (item['foto_url'] != null && item['foto_url'].toString().isNotEmpty)
                                    ? Image.network(
                                        item['foto_url'].toString(),
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) => Icon(
                                          Icons.fastfood_rounded,
                                          size: 26,
                                          color: primaryColor,
                                        ),
                                      )
                                    : Icon(
                                        Icons.fastfood_rounded,
                                        size: 26,
                                        color: primaryColor,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (item['nombre'] ?? 'Platillo').toString(),
                                    style: GoogleFonts.rubik(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (item['descripcion'] != null && item['descripcion'].toString().isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      item['descripcion'].toString(),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: textSecondary,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    '\$${item['precio']} MXN',
                                    style: GoogleFonts.rubik(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: primaryColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),

        const SizedBox(height: 22),

        // 4. BOTONES DE ACCIÓN: EDITAR PUESTO Y MENÚ & VOLVER A PERFIL PERSONAL
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final actualizado = await Navigator.push<Map<String, dynamic>>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => LocalFormScreen(localExistente: puesto),
                      ),
                    );
                    if (actualizado != null) {
                      await _cargarDatos();
                    }
                  },
                  icon: const Icon(Icons.edit_note_rounded, size: 20),
                  label: Text(
                    'Editar puesto y menú',
                    style: GoogleFonts.rubik(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      BusinessModeController.instance.setModoPuesto(false);
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text('Has vuelto a tu Perfil Personal.'),
                        backgroundColor: primaryColor,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.person_outline_rounded, size: 20),
                  label: Text(
                    'Volver a perfil personal',
                    style: GoogleFonts.rubik(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: BorderSide(color: primaryColor, width: 1.4),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 32),
      ],
    );
  }

  /// Tarjeta individual del menú de configuración
  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required bool isDark,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(isDark ? 25 : 8),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Icon(icon, color: iconColor ?? textPrimary, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.rubik(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: textPrimary,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDark
                    ? const Color(0xFF8E8E93)
                    : const Color(0xFF9E9E9E),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
