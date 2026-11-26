import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme/app_colors.dart';
import '../models/spot_item.dart';
import '../screens/chat/chat_screen.dart';
import '../screens/chat/chats_list_screen.dart';
import '../services/chat_service.dart';
import '../services/rating_service.dart';

/// Modal flotante inferior para previsualizar la información de un puesto o artículo
/// cuando el usuario pulsa un marcador en el mapa.
class SpotPreviewModal extends StatefulWidget {
  final SpotItem spot;
  final VoidCallback? onClose;
  final void Function(SpotItem spot)? onDirectionsTap;

  /// Hook para pruebas unitarias: simula el ID del usuario actual
  @visibleForTesting
  static String? mockCurrentUserId;

  const SpotPreviewModal({
    super.key,
    required this.spot,
    this.onClose,
    this.onDirectionsTap,
  });

  /// Método de utilidad para desplegar este modal como un ModalBottomSheet nativo
  static Future<void> show(
    BuildContext context,
    SpotItem spot, {
    void Function(SpotItem spot)? onDirectionsTap,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SpotPreviewModal(
        spot: spot,
        onDirectionsTap: onDirectionsTap,
      ),
    );
  }

  @override
  State<SpotPreviewModal> createState() => _SpotPreviewModalState();
}

class _SpotPreviewModalState extends State<SpotPreviewModal> {
  bool _isLoadingChat = false;
  late Future<RatingSummary> _spotRatingFuture;
  late Future<List<RatingReview>> _spotReviewsFuture;

  @override
  void initState() {
    super.initState();
    _spotRatingFuture = RatingService.getSpotSummary(widget.spot.id);
    _spotReviewsFuture = RatingService.getSpotReviews(
      spotId: widget.spot.id,
      spotTitle: widget.spot.title,
    );
  }

  String? get _currentUserId {
    if (SpotPreviewModal.mockCurrentUserId != null) {
      return SpotPreviewModal.mockCurrentUserId;
    }
    if (ChatService.isSupabaseInitialized) {
      return ChatService.client.auth.currentUser?.id;
    }
    return null;
  }

  /// Evalúa si el usuario autenticado es el propietario de la publicación
  bool get _isSpotOwner {
    final currentUid = _currentUserId;
    final sellerId = widget.spot.sellerId;
    if (currentUid == null || sellerId == null || sellerId.isEmpty) {
      return false;
    }
    return currentUid.toLowerCase().trim() == sellerId.toLowerCase().trim();
  }

  Future<void> _handleChatAction(Color primaryColor) async {
    // Caso VENDEDOR (Propietario del spot): abre la bandeja de interesados de este spot
    if (_isSpotOwner) {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatsListScreen(
            claveSpotFiltro: widget.spot.id,
            spotTituloFiltro: widget.spot.title,
          ),
        ),
      ).then((_) => ChatService.recargarContador());
      return;
    }

    final messenger = ScaffoldMessenger.of(context);

    // Validación de sesión activa:
    var currentUid = _currentUserId;
    if (!ChatService.isSupabaseInitialized && currentUid == null) {
      currentUid = '00000000-0000-0000-0000-000000000000';
    }

    if (currentUid == null || currentUid.isEmpty) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Inicia sesión para acordar un punto de entrega'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final spotId = widget.spot.id;
    var vendedorId = widget.spot.sellerId;

    // Validación de que no sea el mismo vendedor
    if (vendedorId != null && currentUid.toLowerCase().trim() == vendedorId.toLowerCase().trim()) {
      return;
    }

    // Caso COMPRADOR (Interesado):
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Iniciando chat para acordar entrega'),
        backgroundColor: primaryColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );

    setState(() => _isLoadingChat = true);

    try {
      // Si el spot no tenía sellerId, intentar resolverlo desde Supabase
      if ((vendedorId == null || !ChatService.isValidUuid(vendedorId)) &&
          ChatService.isSupabaseInitialized) {
        try {
          final spotData = await ChatService.obtenerDetallesSpot(spotId);
          if (spotData != null && spotData['clave_usuario'] != null) {
            vendedorId = spotData['clave_usuario'].toString().trim();
          }
        } catch (_) {}
      }

      String? chatId;
      if (ChatService.isSupabaseInitialized && vendedorId != null && ChatService.isValidUuid(vendedorId)) {
        // Verificar si ya existe una conversación previa entre comprador y vendedor para este spot
        final chatExistente = await ChatService.client
            .from('chat')
            .select('clave_chat')
            .eq('clave_spot', spotId)
            .eq('clave_comprador', currentUid)
            .eq('clave_vendedor', vendedorId)
            .maybeSingle();

        if (chatExistente != null && chatExistente['clave_chat'] != null) {
          chatId = chatExistente['clave_chat'].toString();
        } else {
          final nuevoChat = await ChatService.client.from('chat').insert({
            'clave_spot': spotId,
            'clave_comprador': currentUid,
            'clave_vendedor': vendedorId,
          }).select('clave_chat').single();
          chatId = nuevoChat['clave_chat']?.toString();
        }
      } else {
        final chatData = await ChatService.obtenerOCrearChat(
          claveSpot: spotId,
          claveVendedor: vendedorId ?? '',
          claveComprador: currentUid,
        );
        chatId = (chatData['clave_chat'] ?? chatData['id'])?.toString();
      }

      final resolvedChatId = chatId;
      if (resolvedChatId == null || resolvedChatId.startsWith('fallback_')) {
        throw Exception('No se pudo obtener un identificador UUID válido');
      }

      if (!mounted) return;
      if (ModalRoute.of(context) is PopupRoute) {
        Navigator.pop(context); // Cerrar bottom sheet si está en un modal
      }

      // 2. Navegar a ChatScreen con los datos completos
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            claveChat: resolvedChatId,
            claveSpot: spotId,
            claveVendedor: vendedorId,
            spotItem: widget.spot,
            spotTitulo: widget.spot.title,
            spotPrecio: widget.spot.price,
            spotFotoUrl: widget.spot.imageUrl,
          ),
        ),
      ).then((_) => ChatService.recargarContador());
    } catch (e) {
      debugPrint('Error al iniciar conversación desde modal: $e');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('No se pudo abrir el chat: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingChat = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final surfaceColor = isDark
        ? AppColors.darkSurface
        : const Color(0xFFFFFFFF);
    final textPrimary = isDark
        ? AppColors.darkTextPrimary
        : AppColors.lightTextPrimary;
    final textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final primaryColor = isDark
        ? AppColors.darkPrimary
        : AppColors.lightPrimary;
    final greenColor = isDark
        ? const Color(0xFF3DD598)
        : const Color(0xFF1B7F4B);
    final pinkColor = isDark
        ? const Color(0xFFFF5288)
        : const Color(0xFFD81B60);
    final cardBorderColor = isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;

    final spot = widget.spot;

    return Container(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: isDark
            ? Border(top: BorderSide(color: cardBorderColor, width: 1))
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 90 : 25),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Drag handle centrado
                Center(
                  child: Container(
                    width: 38,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF4A4640)
                          : const Color(0xFFD6D1C7),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Fila superior: Badge de tipo de puesto y distancia/cerrar
                Row(
                  children: [
                    _buildSpotTypeBadge(
                      spot.type,
                      isDark,
                      greenColor,
                      pinkColor,
                    ),
                    const Spacer(),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.navigation_outlined,
                          size: 13,
                          color: textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          spot.distance,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (widget.onClose != null) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: widget.onClose,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF2D2A26)
                                : const Color(0xFFF0EBE1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 14),

                // Fila principal: Foto miniatura + Título + Categoría + Precio
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Miniatura cuadrada redondeada
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 78,
                        height: 78,
                        color: isDark
                            ? const Color(0xFF2D2A26)
                            : const Color(0xFFF2ECE1),
                        child:
                            spot.imageUrl != null && spot.imageUrl!.isNotEmpty
                            ? Image.network(
                                spot.imageUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    _buildFallbackThumbnail(
                                      spot,
                                      primaryColor,
                                      pinkColor,
                                    ),
                              )
                            : _buildFallbackThumbnail(
                                spot,
                                primaryColor,
                                pinkColor,
                              ),
                      ),
                    ),

                    const SizedBox(width: 14),

                    // Textos informativos
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Categoría
                          Text(
                            spot.displayCategory.toUpperCase(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),

                          // Título del puesto / artículo
                          Text(
                            spot.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.rubik(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 5),

                          // Precio en naranja mandarina
                          Text(
                            spot.formattedPrice,
                            style: GoogleFonts.rubik(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          _buildSpotRating(textSecondary),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Separador sutil
                Divider(
                  color: isDark
                      ? const Color(0xFF2E2B27)
                      : const Color(0xFFEBE6DC),
                  height: 1,
                ),

                const SizedBox(height: 14),

                _buildSpotReviews(textPrimary, textSecondary, isDark),

                const SizedBox(height: 14),

                // Sección condicional según SpotType
                if (spot.isLocalBusiness)
                  _buildLocalBusinessSection(
                    context,
                    spot,
                    textPrimary,
                    textSecondary,
                    greenColor,
                    primaryColor,
                  )
                else
                  _buildResellerSection(
                    context,
                    spot,
                    textPrimary,
                    textSecondary,
                    primaryColor,
                    isDark,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSpotReviews(
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    return FutureBuilder<List<RatingReview>>(
      future: _spotReviewsFuture,
      builder: (context, snapshot) {
        Widget content;
        if (snapshot.connectionState == ConnectionState.waiting) {
          content = const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        } else if (snapshot.hasError) {
          content = Text(
            'No se pudieron cargar las opiniones.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: textSecondary,
            ),
          );
        } else if (snapshot.data!.isEmpty) {
          content = Text(
            'Aún no hay opiniones para este producto.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: textSecondary,
            ),
          );
        } else {
          content = Column(
            children: snapshot.data!
                .map(
                  (review) => _buildSpotReviewCard(
                    review,
                    textPrimary,
                    textSecondary,
                    isDark,
                  ),
                )
                .toList(),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Opiniones de compradores',
              style: GoogleFonts.rubik(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            content,
          ],
        );
      },
    );
  }

  Widget _buildSpotReviewCard(
    RatingReview review,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
  ) {
    final date = review.date?.toLocal();
    final dateLabel = date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/'
              '${date.month.toString().padLeft(2, '0')}/'
              '${date.year}';
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFF8F6F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.star_rounded,
                size: 17,
                color: Color(0xFFF0A500),
              ),
              const SizedBox(width: 3),
              Text(
                '${review.rating}/5',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  review.buyerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: textSecondary,
                  ),
                ),
              ),
              if (dateLabel.isNotEmpty)
                Text(
                  dateLabel,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            review.comment?.trim().isNotEmpty == true
                ? review.comment!
                : 'Sin comentario',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpotRating(Color textSecondary) {
    return FutureBuilder<RatingSummary>(
      future: _spotRatingFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(height: 16);
        }
        if (snapshot.hasError) {
          return Text(
            'Calificación no disponible',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: textSecondary,
            ),
          );
        }

        final summary = snapshot.data!;
        final label = summary.count == 0
            ? 'Sin calificaciones'
            : '${summary.average.toStringAsFixed(1)} · ${summary.count} '
                  '${summary.count == 1 ? 'calificación' : 'calificaciones'}';
        return Row(
          children: [
            Icon(
              Icons.star_rounded,
              size: 15,
              color: summary.count == 0
                  ? textSecondary
                  : const Color(0xFFF0A500),
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
          ],
        );
      },
    );
  }

  /// Badge representativo del tipo de puesto
  Widget _buildSpotTypeBadge(
    SpotType type,
    bool isDark,
    Color greenColor,
    Color pinkColor,
  ) {
    final isLocal = type == SpotType.localBusiness;
    final badgeColor = isLocal ? greenColor : pinkColor;
    final label = isLocal ? 'Local / Puesto fijo' : 'Vendedor particular';
    final icon = isLocal
        ? Icons.storefront_rounded
        : Icons.person_pin_circle_rounded;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: badgeColor.withAlpha(isDark ? 35 : 22),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: badgeColor.withAlpha(isDark ? 90 : 70),
          width: 0.9,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: badgeColor),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }

  /// Sección condicional para puestos fijos / locales
  Widget _buildLocalBusinessSection(
    BuildContext context,
    SpotItem spot,
    Color textPrimary,
    Color textSecondary,
    Color greenColor,
    Color primaryColor,
  ) {
    final address = spot.exactAddress ?? 'Dirección disponible en colonia';
    final isOwner = _isSpotOwner;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.storefront, size: 19, color: greenColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                address,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: textPrimary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final messenger = ScaffoldMessenger.of(context);
                    messenger.hideCurrentSnackBar();
                    messenger.showSnackBar(
                      SnackBar(
                        content: const Text('Calculando ruta...'),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    );
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                    if (widget.onDirectionsTap != null) {
                      widget.onDirectionsTap!(widget.spot);
                    }
                  },
                  icon: const Icon(Icons.navigation_rounded, size: 18),
                  label: Text(
                    'Cómo llegar',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: greenColor,
                    foregroundColor: Colors.white,
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isLoadingChat
                      ? null
                      : () => _handleChatAction(primaryColor),
                  icon: _isLoadingChat
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(
                          isOwner
                              ? Icons.question_answer_outlined
                              : Icons.chat_bubble_outline_rounded,
                          size: 18,
                        ),
                  label: Text(
                    isOwner ? 'Interesados' : 'Contactar',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 14.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Sección condicional para vendedores particulares / revendedores
  Widget _buildResellerSection(
    BuildContext context,
    SpotItem spot,
    Color textPrimary,
    Color textSecondary,
    Color primaryColor,
    bool isDark,
  ) {
    final points =
        spot.meetingPoints ?? const ['OXXO Glorieta', 'Kiosco Plaza'];
    final isOwner = _isSpotOwner;

    final buttonLabel = isOwner
        ? 'Ver mensajes de interesados'
        : 'Acordar punto de entrega';
    final buttonIcon = isOwner
        ? Icons.question_answer_outlined
        : Icons.chat_bubble_outline_rounded;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Puntos de entrega:',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: points.map((point) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF2D2A26)
                    : const Color(0xFFF5F1E9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF38342F)
                      : const Color(0xFFE2DDD5),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.place_outlined, size: 13, color: primaryColor),
                  const SizedBox(width: 4),
                  Text(
                    point,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.onDirectionsTap != null && widget.spot.position != null) ...[
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      final messenger = ScaffoldMessenger.of(context);
                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(
                        SnackBar(
                          content: const Text('Calculando ruta...'),
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                      if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    }
                      widget.onDirectionsTap!(widget.spot);
                    },
                    icon: const Icon(Icons.navigation_rounded, size: 18),
                    label: Text(
                      'Cómo llegar',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B7F4B),
                      foregroundColor: Colors.white,
                      elevation: 1.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _isLoadingChat
                      ? null
                      : () => _handleChatAction(primaryColor),
                  icon: _isLoadingChat
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Icon(buttonIcon, size: 18),
                  label: Text(
                    buttonLabel,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Miniatura de reserva en caso de fallo o ausencia de imagen
  Widget _buildFallbackThumbnail(
    SpotItem spot,
    Color primaryColor,
    Color pinkColor,
  ) {
    final isBazar =
        spot.category.toLowerCase().contains('bazar') ||
        spot.category.toLowerCase().contains('ropa');

    return Center(
      child: isBazar
          ? Image.asset(
              'assets/images/logo.png',
              width: 34,
              height: 34,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) =>
                  Icon(Icons.checkroom_rounded, size: 32, color: pinkColor),
            )
          : Icon(Icons.fastfood_rounded, size: 32, color: primaryColor),
    );
  }
}
