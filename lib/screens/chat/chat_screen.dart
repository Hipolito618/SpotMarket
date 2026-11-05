import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/chat_message.dart';
import '../../models/spot_item.dart';
import '../../services/chat_service.dart';

/// Pantalla de conversación en tiempo real entre comprador y vendedor para spotMarket
class ChatScreen extends StatefulWidget {
  /// Identificador del spot sobre el que se conversa
  final dynamic claveSpot;

  /// Identificador del vendedor (dueño del spot)
  final dynamic claveVendedor;

  /// Identificador directo de la sala de chat (si ya existe)
  final dynamic claveChat;

  /// Modelo opcional del Spot para desplegar el banner de inmediato
  final SpotItem? spotItem;

  /// Título opcional del Spot
  final String? spotTitulo;

  /// Precio opcional del Spot
  final double? spotPrecio;

  /// URL opcional de la foto de portada del Spot
  final String? spotFotoUrl;

  /// Nombre del vendedor para la cabecera
  final String? vendedorNombre;

  /// Foto de perfil del vendedor
  final String? vendedorFotoUrl;

  /// Rol del vendedor ("Vendedor", "Vecino", etc.)
  final String? vendedorRol;

  /// Callback opcional al presionar el banner del producto
  final VoidCallback? onSpotTap;

  /// Hook para pruebas unitarias de selección de imágenes
  @visibleForTesting
  static Future<XFile?> Function(ImageSource source)? mockPickImage;

  const ChatScreen({
    super.key,
    this.claveSpot,
    this.claveVendedor,
    this.claveChat,
    this.spotItem,
    this.spotTitulo,
    this.spotPrecio,
    this.spotFotoUrl,
    this.vendedorNombre,
    this.vendedorFotoUrl,
    this.vendedorRol,
    this.onSpotTap,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  dynamic _claveChat;
  bool _isLoadingChat = true;
  bool _isSending = false;

  // Datos dinámicos del producto y vendedor
  String? _spotTitulo;
  double? _spotPrecio;
  String? _spotFotoUrl;
  String _vendedorNombre = 'Vendedor';
  String? _vendedorFotoUrl;
  String _vendedorRol = 'Vendedor';

  String get _currentUserId {
    if (ChatService.isSupabaseInitialized) {
      return ChatService.client.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000';
    }
    return 'usuario_actual_local';
  }

  @override
  void initState() {
    super.initState();
    _inicializarDatos();
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _inicializarDatos() async {
    // 1. Asignar valores inmediatos recibidos por constructor
    _spotTitulo = widget.spotItem?.title ?? widget.spotTitulo ?? 'Producto';
    _spotPrecio = widget.spotItem?.price ?? widget.spotPrecio ?? 0.0;
    _spotFotoUrl = widget.spotItem?.imageUrl ?? widget.spotFotoUrl;
    _vendedorNombre = widget.vendedorNombre ?? 'Laura';
    _vendedorFotoUrl = widget.vendedorFotoUrl;
    _vendedorRol = widget.vendedorRol ?? 'Vendedor';

    // 2. Si ya recibimos la clave_chat directa
    if (widget.claveChat != null) {
      final chatStr = widget.claveChat.toString().trim();
      if (!chatStr.startsWith('fallback_')) {
        setState(() {
          _claveChat = chatStr;
          _isLoadingChat = false;
        });
        _cargarDetallesFaltantes();
        return;
      }
    }

    // 3. Obtener o crear sala en Supabase
    try {
      final chatData = await ChatService.obtenerOCrearChat(
        claveSpot: widget.claveSpot ?? widget.spotItem?.id ?? 1,
        claveVendedor: widget.claveVendedor,
        claveComprador: _currentUserId,
      );

      final chatId = (chatData['clave_chat'] ?? chatData['id'])?.toString();
      if (chatId == null || chatId.startsWith('fallback_')) {
        throw Exception('Identificador de sala no disponible');
      }

      if (!mounted) return;
      setState(() {
        _claveChat = chatId;
        _isLoadingChat = false;
      });

      _cargarDetallesFaltantes();
    } catch (e) {
      debugPrint('Error al inicializar sala de chat: $e');
      if (!mounted) return;
      setState(() {
        _claveChat = null; // No asignar identificador sintético 'fallback_'
        _isLoadingChat = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo inicializar la conversación: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// Carga datos complementarios del spot o usuario si no vinieron en el constructor
  Future<void> _cargarDetallesFaltantes() async {
    final spotId = widget.claveSpot ?? widget.spotItem?.id;
    if (spotId != null && (_spotFotoUrl == null || _spotTitulo == 'Producto')) {
      final spotData = await ChatService.obtenerDetallesSpot(spotId);
      if (spotData != null && mounted) {
        setState(() {
          _spotTitulo = spotData['titulo']?.toString() ?? _spotTitulo;
          if (spotData['precio'] != null) {
            _spotPrecio = double.tryParse(spotData['precio'].toString()) ?? _spotPrecio;
          }
          final fotos = spotData['foto_spot'] as List<dynamic>?;
          if (fotos != null && fotos.isNotEmpty) {
            for (final f in fotos) {
              if (f is Map) {
                if (f['es_portada'] == true && f['url_foto'] != null) {
                  _spotFotoUrl = f['url_foto'].toString();
                  break;
                }
                _spotFotoUrl ??= f['url_foto']?.toString();
              }
            }
          }
        });
      }
    }

    final vendedorId = widget.claveVendedor;
    if (vendedorId != null && widget.vendedorNombre == null) {
      final usuarioData = await ChatService.obtenerDetallesUsuario(vendedorId);
      if (usuarioData != null && mounted) {
        setState(() {
          _vendedorNombre = usuarioData['nombre_usuario']?.toString() ?? _vendedorNombre;
          _vendedorFotoUrl = usuarioData['foto_perfil']?.toString() ?? _vendedorFotoUrl;
          final rolMap = usuarioData['rol'];
          if (rolMap is Map && rolMap['nombre_rol'] != null) {
            _vendedorRol = rolMap['nombre_rol'].toString();
          }
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _enviarTexto() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    if (_claveChat == null || _claveChat!.toString().startsWith('fallback_')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay una conversación activa con un identificador válido'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    _textController.clear();
    setState(() => _isSending = true);

    try {
      await ChatService.enviarMensaje(
        claveChat: _claveChat,
        claveEmisor: _currentUserId,
        contenido: text,
      );
      _scrollToBottom();
    } catch (e) {
      debugPrint('Error al enviar mensaje: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('No se pudo enviar el mensaje: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _seleccionarYEnviarFoto(ImageSource source) async {
    if (_claveChat == null || _claveChat!.toString().startsWith('fallback_')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hay una conversación activa con un identificador válido'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    try {
      XFile? image;
      if (ChatScreen.mockPickImage != null) {
        image = await ChatScreen.mockPickImage!(source);
      } else {
        image = await _imagePicker.pickImage(
          source: source,
          maxWidth: 1200,
          imageQuality: 85,
        );
      }

      if (image == null) return;

      setState(() => _isSending = true);

      final url = await ChatService.subirAdjunto(image);
      if (url != null && url.isNotEmpty) {
        await ChatService.enviarMensaje(
          claveChat: _claveChat,
          claveEmisor: _currentUserId,
          contenido: '',
          urlAdjunto: url,
        );
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Error al adjuntar imagen en chat: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al adjuntar foto: $e'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Paleta de diseño spotMarket según especificaciones
    final scaffoldBg = isDark ? const Color(0xFF141311) : const Color(0xFFF8F6F2);
    final surfaceBg = isDark ? const Color(0xFF23211E) : const Color(0xFFFFFFFF);
    final borderColor = isDark ? const Color(0xFF33302B) : const Color(0xFFEFECE6);
    final textPrimary = isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A);
    final textSecondary = isDark ? const Color(0xFFA8A39A) : const Color(0xFF78716C);
    const orangePrimary = Color(0xFFF05A24);

    return Scaffold(
      backgroundColor: scaffoldBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            // 1. CABECERA PERSONALIZADA (APPBAR)
            _buildCustomAppBar(
              isDark: isDark,
              surfaceBg: surfaceBg,
              borderColor: borderColor,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
            ),

            // 2. BANNER DE CONTEXTO DEL SPOT (FIJO TRAS LA CABECERA)
            _buildSpotContextBanner(
              isDark: isDark,
              surfaceBg: surfaceBg,
              borderColor: borderColor,
              textPrimary: textPrimary,
              orangePrimary: orangePrimary,
            ),

            // 3. CUERPO DE CONVERSACIÓN / STREAM DE MENSAJES
            Expanded(
              child: _isLoadingChat
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: orangePrimary,
                        strokeWidth: 2.5,
                      ),
                    )
                  : StreamBuilder<List<Map<String, dynamic>>>(
                      stream: ChatService.obtenerStreamMensajes(_claveChat),
                      builder: (context, snapshot) {
                        final rawList = snapshot.data ?? [];
                        final messages = rawList.map((m) => ChatMessage.fromMap(m)).toList();

                        if (messages.isEmpty) {
                          return _buildEmptyState(textSecondary);
                        }

                        // Auto-scroll al final con nuevos mensajes
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (_scrollController.hasClients) {
                            _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
                          }
                        });

                        return ListView.builder(
                          controller: _scrollController,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final msg = messages[index];
                            final isMine = msg.esMio(_currentUserId);
                            return _buildMessageBubble(
                              message: msg,
                              isMine: isMine,
                              isDark: isDark,
                              orangePrimary: orangePrimary,
                            );
                          },
                        );
                      },
                    ),
            ),

            // 4. BARRA DE ENTRADA DE MENSAJES (INPUT BAR)
            _buildInputBar(
              isDark: isDark,
              surfaceBg: surfaceBg,
              borderColor: borderColor,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              orangePrimary: orangePrimary,
            ),
          ],
        ),
      ),
    );
  }

  /// Cabecera personalizada con avatar, indicador verde activo y acciones
  Widget _buildCustomAppBar({
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceBg,
        border: Border(
          bottom: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          // Botón de retroceso
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 28,
              color: textPrimary,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),

          const SizedBox(width: 4),

          // Avatar con indicador de estado verde
          Stack(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: isDark ? const Color(0xFF33302B) : const Color(0xFFEDE9E3),
                backgroundImage: (_vendedorFotoUrl != null && _vendedorFotoUrl!.startsWith('http'))
                    ? NetworkImage(_vendedorFotoUrl!)
                    : null,
                child: (_vendedorFotoUrl == null || !_vendedorFotoUrl!.startsWith('http'))
                    ? Text(
                        _vendedorNombre.isNotEmpty ? _vendedorNombre[0].toUpperCase() : 'V',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: textPrimary,
                        ),
                      )
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: surfaceBg,
                      width: 1.8,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(width: 10),

          // Nombre y Rol
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _vendedorNombre,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  '$_vendedorRol • spotMarket',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFD97706),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // Acciones: Búsqueda y opciones
          IconButton(
            onPressed: () {},
            icon: Icon(Icons.search_rounded, color: textPrimary, size: 22),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
          IconButton(
            onPressed: () {},
            icon: Icon(Icons.more_horiz_rounded, color: textPrimary, size: 22),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),
        ],
      ),
    );
  }

  /// Banner de contexto del producto fijado bajo la cabecera
  Widget _buildSpotContextBanner({
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color orangePrimary,
  }) {
    final precioFormatted = '\$${(_spotPrecio ?? 0.0).toStringAsFixed(0)}';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 35 : 8),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            if (widget.onSpotTap != null) {
              widget.onSpotTap!();
            } else {
              ScaffoldMessenger.of(context).hideCurrentSnackBar();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Viendo detalles de: $_spotTitulo'),
                  duration: const Duration(seconds: 1),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                // Miniatura de la foto de portada
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 48,
                    height: 48,
                    color: isDark ? const Color(0xFF2E2B27) : const Color(0xFFEFECE6),
                    child: (_spotFotoUrl != null && _spotFotoUrl!.isNotEmpty)
                        ? Image.network(
                            _spotFotoUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.storefront_rounded,
                              color: orangePrimary,
                              size: 24,
                            ),
                          )
                        : Icon(
                            Icons.storefront_rounded,
                            color: orangePrimary,
                            size: 24,
                          ),
                  ),
                ),

                const SizedBox(width: 12),

                // Título y Precio
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _spotTitulo ?? 'Producto',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        precioFormatted,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: orangePrimary,
                        ),
                      ),
                    ],
                  ),
                ),

                // Chip de estado ("Activo")
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E3A2B) : const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Activo',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Estado inicial amigable cuando la conversación es nueva
  Widget _buildEmptyState(Color textSecondary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: const Color(0xFFF05A24).withAlpha(18),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: Color(0xFFF05A24),
                size: 28,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Inicia la conversación con el vendedor sobre este producto',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Renderizado de burbuja de mensaje con soporte para texto, imagen y hora
  Widget _buildMessageBubble({
    required ChatMessage message,
    required bool isMine,
    required bool isDark,
    required Color orangePrimary,
  }) {
    // Configuración visual según emisor y tema
    final bubbleBg = isMine
        ? orangePrimary
        : (isDark ? const Color(0xFF2E2B27) : const Color(0xFFEFECE6));

    final textColor = isMine
        ? Colors.white
        : (isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A));

    final timeColor = isDark ? const Color(0xFF8C887E) : const Color(0xFF9E9E9E);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          // Burbuja principal
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.76,
            ),
            decoration: BoxDecoration(
              color: bubbleBg,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: message.tieneAdjunto && message.contenido.isEmpty
                ? const EdgeInsets.all(4)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Imagen adjunta si existe
                if (message.tieneAdjunto) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      constraints: const BoxConstraints(
                        maxWidth: 220,
                        maxHeight: 220,
                      ),
                      color: Colors.black12,
                      child: Image.network(
                        message.urlAdjunto!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Padding(
                          padding: EdgeInsets.all(16),
                          child: Icon(Icons.broken_image_rounded, color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                  if (message.contenido.isNotEmpty) const SizedBox(height: 8),
                ],

                // Contenido textual
                if (message.contenido.isNotEmpty)
                  Text(
                    message.contenido,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14.5,
                      fontWeight: isMine ? FontWeight.w500 : FontWeight.w400,
                      color: textColor,
                      height: 1.35,
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: 3),

          // Hora de envío (ej. '12:10 PM')
          Padding(
            padding: EdgeInsets.only(left: isMine ? 0 : 4, right: isMine ? 4 : 0),
            child: Text(
              message.formatoHora,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11.5,
                fontWeight: FontWeight.w400,
                color: timeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Barra inferior para redactar mensajes y adjuntar fotografías
  Widget _buildInputBar({
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    final inputBg = isDark ? const Color(0xFF1A1917) : const Color(0xFFF8F6F2);
    final buttonCircleBg = isDark ? const Color(0xFF2E2B27) : const Color(0xFFF2EFE9);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceBg,
        border: Border(
          top: BorderSide(color: borderColor, width: 1),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Botón '+' para galería u opciones
          _buildCircleIconButton(
            icon: Icons.add_rounded,
            iconSize: 22,
            bgColor: buttonCircleBg,
            iconColor: textSecondary,
            onTap: () => _seleccionarYEnviarFoto(ImageSource.gallery),
          ),

          const SizedBox(width: 6),

          // Botón de cámara fotográfica
          _buildCircleIconButton(
            icon: Icons.camera_alt_outlined,
            iconSize: 19,
            bgColor: buttonCircleBg,
            iconColor: textSecondary,
            onTap: () => _seleccionarYEnviarFoto(ImageSource.camera),
          ),

          const SizedBox(width: 8),

          // Campo de texto en cápsula redondeada
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              decoration: BoxDecoration(
                color: inputBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      maxLines: 4,
                      minLines: 1,
                      textCapitalization: TextCapitalization.sentences,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Escribe un mensaje...',
                        hintStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          color: textSecondary.withAlpha(160),
                          fontWeight: FontWeight.w400,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 9),
                      ),
                      onSubmitted: (_) => _enviarTexto(),
                    ),
                  ),
                  Icon(
                    Icons.sentiment_satisfied_alt_outlined,
                    color: textSecondary.withAlpha(170),
                    size: 21,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Botón de envío mandarina
          GestureDetector(
            onTap: _isSending ? null : _enviarTexto,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: orangePrimary,
                shape: BoxShape.circle,
              ),
              child: _isSending
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
                    )
                  : const Center(
                      child: Icon(
                        Icons.near_me_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// Botón circular para acciones secundarias
  Widget _buildCircleIconButton({
    required IconData icon,
    required double iconSize,
    required Color bgColor,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: iconSize,
            color: iconColor,
          ),
        ),
      ),
    );
  }
}
