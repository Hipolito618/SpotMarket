import 'package:flutter/material.dart';
import 'package:flutter_chat_types/flutter_chat_types.dart' as types;
import 'package:flutter_chat_ui/flutter_chat_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';

import '../../main.dart' show supabase;
import '../../models/spot_item.dart';
import '../../services/chat_service.dart';
import '../../services/rating_service.dart';

/// Pantalla de conversación en tiempo real entre comprador y vendedor para spotMarket
/// basada en 'flutter_chat_ui' y 'flutter_chat_types' conectada a Supabase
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

  /// Hook para pruebas unitarias de envío de mensajes
  @visibleForTesting
  static Future<void> Function(dynamic claveChat, String text)? mockSendMessage;

  /// Hook para pruebas unitarias de stream de mensajes
  @visibleForTesting
  static Stream<List<Map<String, dynamic>>> Function(dynamic claveChat)?
  mockStreamMensajes;

  @visibleForTesting
  static String? mockCurrentUserId;

  @visibleForTesting
  static Future<void> Function(dynamic claveChat)? mockMarcarLeidos;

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
  final ImagePicker _imagePicker = ImagePicker();

  dynamic _claveChat;
  bool _isLoadingChat = true;
  bool _isSubmittingRating = false;

  // Datos dinámicos del producto y vendedor
  String? _spotTitulo;
  double? _spotPrecio;
  String? _spotFotoUrl;
  String _vendedorNombre = 'Vendedor';
  String? _vendedorFotoUrl;
  String _vendedorRol = 'Vendedor';

  /// Usuario autenticado actual en formato 'types.User'
  types.User get _currentUser {
    if (ChatScreen.mockCurrentUserId != null) {
      return types.User(id: ChatScreen.mockCurrentUserId!);
    }
    final user = ChatService.isSupabaseInitialized
        ? supabase.auth.currentUser
        : null;
    return types.User(id: user?.id ?? 'usuario_actual_local');
  }

  bool get _canRateSeller {
    final sellerId = widget.claveVendedor?.toString().trim();
    final chatId = (widget.claveChat ?? _claveChat)?.toString().trim();
    return ChatService.isValidUuid(_currentUser.id) &&
        ChatService.isValidUuid(sellerId) &&
        ChatService.isValidUuid(chatId) &&
        sellerId!.toLowerCase() != _currentUser.id.toLowerCase();
  }

  Future<void> _rateSeller() async {
    setState(() => _isSubmittingRating = true);
    final chatId = (widget.claveChat ?? _claveChat).toString();
    try {
      final existing = await RatingService.getChatRating(chatId);
      if (!mounted) return;

      var rating = 5.0;
      var comment = '';
      var submitting = false;
      final submitted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final textColor = Theme.of(context).colorScheme.onSurface;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  24,
                  24,
                  24,
                  24 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      existing == null
                          ? 'Calificar vendedor'
                          : 'Ya calificaste esta conversación',
                      style: GoogleFonts.plusJakartaSans(
                        color: textColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (existing == null) ...[
                      RatingBar.builder(
                        initialRating: rating,
                        minRating: 1,
                        allowHalfRating: false,
                        itemCount: 5,
                        itemSize: 38,
                        itemPadding: const EdgeInsets.symmetric(horizontal: 4),
                        itemBuilder: (_, _) => const Icon(
                          Icons.star_rounded,
                          color: Color(0xFFFFB300),
                        ),
                        onRatingUpdate: (value) => rating = value,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        maxLength: 1000,
                        maxLines: 3,
                        onChanged: (value) => comment = value,
                        decoration: const InputDecoration(
                          labelText: 'Comentario (opcional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: submitting
                              ? null
                              : () async {
                                  setSheetState(() => submitting = true);
                                  try {
                                    await RatingService.submitRating(
                                      chatId: chatId,
                                      rating: rating.round(),
                                      comment: comment,
                                    );
                                    if (sheetContext.mounted) {
                                      Navigator.pop(sheetContext, true);
                                    }
                                  } catch (error) {
                                    if (!sheetContext.mounted) return;
                                    setSheetState(() => submitting = false);
                                    ScaffoldMessenger.of(sheetContext)
                                      ..hideCurrentSnackBar()
                                      ..showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'No se pudo guardar la calificación: $error',
                                          ),
                                          backgroundColor: Colors.redAccent,
                                        ),
                                      );
                                  }
                                },
                          child: submitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Enviar calificación'),
                        ),
                      ),
                    ] else ...[
                      RatingBarIndicator(
                        rating: (existing['puntuacion'] as num).toDouble(),
                        itemCount: 5,
                        itemSize: 30,
                        itemBuilder: (_, _) => const Icon(
                          Icons.star_rounded,
                          color: Color(0xFFFFB300),
                        ),
                      ),
                      if ((existing['comentario'] as String?)?.isNotEmpty ==
                          true) ...[
                        const SizedBox(height: 12),
                        Text(
                          existing['comentario'] as String,
                          style: TextStyle(color: textColor),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Solo se permite una calificación por conversación.',
                        style: TextStyle(
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      );
      if (submitted == true && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('Gracias por tu calificación.')),
          );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo consultar la calificación: $error'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmittingRating = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _inicializarDatos();
  }

  Future<void> _inicializarDatos() async {
    // 1. Asignar valores inmediatos recibidos por constructor
    final isLocal = widget.spotItem?.type == SpotType.localBusiness || widget.vendedorRol == 'Local';
    _spotTitulo = widget.spotItem?.title ?? widget.spotTitulo ?? 'Producto';
    _spotPrecio = widget.spotItem?.price ?? widget.spotPrecio ?? 0.0;
    _spotFotoUrl = widget.spotItem?.imageUrl ?? widget.spotFotoUrl;
    _vendedorNombre = widget.vendedorNombre ?? (isLocal ? _spotTitulo! : 'Laura');
    _vendedorFotoUrl = widget.vendedorFotoUrl ?? (isLocal ? _spotFotoUrl : null);
    _vendedorRol = widget.vendedorRol ?? (isLocal ? 'Local' : 'Vendedor');

    // 2. Si ya recibimos la clave_chat directa
    if (widget.claveChat != null) {
      final chatStr = widget.claveChat.toString().trim();
      if (!chatStr.startsWith('fallback_')) {
        setState(() {
          _claveChat = chatStr;
          _isLoadingChat = false;
        });
        _cargarDetallesFaltantes();
        _marcarMensajesComoLeidos();
        return;
      }
    }

    // 3. Obtener o crear sala en Supabase
    try {
      final chatData = await ChatService.obtenerOCrearChat(
        claveSpot: widget.claveSpot ?? widget.spotItem?.id ?? 1,
        claveVendedor: widget.claveVendedor,
        claveComprador: _currentUser.id,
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
      _marcarMensajesComoLeidos();
    } catch (e) {
      debugPrint('Error al inicializar sala de chat: $e');
      if (!mounted) return;
      setState(() {
        _claveChat = null;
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
    bool isLocalSpot = false;
    if (spotId != null) {
      final spotData = await ChatService.obtenerDetallesSpot(spotId);
      if (spotData != null && mounted) {
        isLocalSpot = (spotData['es_local'] ?? spotData['Es_local']) == true;
        setState(() {
          _spotTitulo = spotData['titulo']?.toString() ?? _spotTitulo;
          if (spotData['precio'] != null) {
            _spotPrecio =
                double.tryParse(spotData['precio'].toString()) ?? _spotPrecio;
          }
          final spotFoto = (spotData['foto_url'] ?? spotData['Foto_url'])?.toString();
          if (spotFoto != null && spotFoto.isNotEmpty) {
            _spotFotoUrl = spotFoto;
          } else {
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
          }

          if (isLocalSpot) {
            _vendedorNombre = spotData['titulo']?.toString() ?? _vendedorNombre;
            _vendedorFotoUrl = _spotFotoUrl ?? _vendedorFotoUrl;
            _vendedorRol = 'Local';
          }
        });
      }
    }

    final vendedorId = widget.claveVendedor;
    if (!isLocalSpot && vendedorId != null && (_vendedorFotoUrl == null || widget.vendedorNombre == null)) {
      final usuarioData = await ChatService.obtenerDetallesUsuario(vendedorId);
      if (usuarioData != null && mounted) {
        setState(() {
          _vendedorNombre =
              widget.vendedorNombre ?? usuarioData['nombre_usuario']?.toString() ?? _vendedorNombre;
          _vendedorFotoUrl =
              widget.vendedorFotoUrl ?? usuarioData['foto_perfil']?.toString() ?? _vendedorFotoUrl;
          final rolMap = usuarioData['rol'];
          if (rolMap is Map && rolMap['nombre_rol'] != null) {
            _vendedorRol = widget.vendedorRol ?? rolMap['nombre_rol'].toString();
          }
        });
      }
    }

    // Si el usuario actual es el vendedor, consultar los datos del comprador
    if (_claveChat != null && widget.claveVendedor?.toString() == _currentUser.id && ChatService.isSupabaseInitialized) {
      try {
        final chatDetails = await supabase
            .from('chat')
            .select('''
              clave_comprador,
              comprador:usuario!chat_clave_comprador_fkey(nombre_usuario, foto_perfil)
            ''')
            .eq('clave_chat', _claveChat)
            .maybeSingle();

        if (chatDetails != null && chatDetails['comprador'] != null && mounted) {
          final comp = chatDetails['comprador'] as Map<String, dynamic>;
          setState(() {
            _vendedorNombre = widget.vendedorNombre ?? comp['nombre_usuario']?.toString() ?? _vendedorNombre;
            _vendedorFotoUrl = widget.vendedorFotoUrl ?? comp['foto_perfil']?.toString() ?? _vendedorFotoUrl;
            _vendedorRol = widget.vendedorRol ?? 'Comprador';
          });
        }
      } catch (e) {
        debugPrint('Nota al consultar comprador de la conversación: $e');
      }
    }
  }

  /// Stream de mensajes en tiempo real usando 'num_consecutiva' como llave primaria
  Stream<List<Map<String, dynamic>>> _streamMensajes(dynamic claveChat) {
    final Stream<List<Map<String, dynamic>>> baseStream;
    if (ChatScreen.mockStreamMensajes != null) {
      baseStream = ChatScreen.mockStreamMensajes!(claveChat);
    } else if (!ChatService.isSupabaseInitialized) {
      baseStream = ChatService.obtenerStreamMensajes(claveChat);
    } else {
      baseStream = supabase
          .from('mensaje')
          .stream(primaryKey: ['num_consecutiva'])
          .eq('clave_chat', claveChat)
          .order('num_consecutiva', ascending: false);
    }

    return baseStream.map((messages) {
      final hasUnread = messages.any((m) =>
          m['clave_emisor']?.toString() != _currentUser.id &&
          m['leido'] != true);
      if (hasUnread) {
        _marcarMensajesComoLeidos();
      }
      return messages;
    });
  }

  /// Marca como leídos los mensajes recibidos en esta sala
  Future<void> _marcarMensajesComoLeidos() async {
    final chatRoomId = widget.claveChat ?? _claveChat;
    if (chatRoomId == null) return;
    try {
      if (ChatScreen.mockMarcarLeidos != null) {
        await ChatScreen.mockMarcarLeidos!(chatRoomId);
        ChatService.recargarContador();
        return;
      }
      if (ChatService.isSupabaseInitialized) {
        await supabase
            .from('mensaje')
            .update({'leido': true})
            .eq('clave_chat', chatRoomId)
            .neq('clave_emisor', _currentUser.id)
            .or('leido.is.null,leido.eq.false');
      } else {
        await ChatService.marcarMensajesComoLeidos(
          claveChat: chatRoomId,
          currentUserId: _currentUser.id,
        );
      }
      ChatService.recargarContador();
    } catch (e) {
      debugPrint('Error al marcar mensajes como leídos: $e');
    }
  }

  /// Envío de mensajes con onSendPressed de flutter_chat_ui
  Future<void> _handleSendPressed(types.PartialText mensaje) async {
    final text = mensaje.text.trim();
    if (text.isEmpty) return;

    final chatRoomId = widget.claveChat ?? _claveChat;
    if (chatRoomId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No hay una conversación activa con un identificador válido',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    try {
      if (ChatScreen.mockSendMessage != null) {
        await ChatScreen.mockSendMessage!(chatRoomId, text);
      } else if (ChatService.isSupabaseInitialized) {
        // Inserta en 'mensaje' sin enviar 'num_consecutiva' (se autogenera en BD)
        await supabase.from('mensaje').insert({
          'clave_chat': chatRoomId,
          'clave_emisor': _currentUser.id,
          'contenido': mensaje.text,
          'fecha_envio': DateTime.now().toUtc().toIso8601String(),
          'leido': false,
        });
      } else {
        await ChatService.enviarMensaje(
          claveChat: chatRoomId,
          claveEmisor: _currentUser.id,
          contenido: text,
        );
      }
    } catch (e) {
      debugPrint('Error al enviar mensaje: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al enviar mensaje: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  /// Selección y envío de fotos
  Future<void> _seleccionarYEnviarFoto(ImageSource source) async {
    final chatRoomId = widget.claveChat ?? _claveChat;
    if (chatRoomId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No hay una conversación activa con un identificador válido',
          ),
          backgroundColor: Colors.redAccent,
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

      final url = await ChatService.subirAdjunto(image);
      if (url != null && url.isNotEmpty) {
        if (ChatService.isSupabaseInitialized) {
          await supabase.from('mensaje').insert({
            'clave_chat': chatRoomId,
            'clave_emisor': _currentUser.id,
            'contenido': '',
            'url_adjunto': url,
            'fecha_envio': DateTime.now().toUtc().toIso8601String(),
            'leido': false,
          });
        } else {
          await ChatService.enviarMensaje(
            claveChat: chatRoomId,
            claveEmisor: _currentUser.id,
            contenido: '',
            urlAdjunto: url,
          );
        }
      }
    } catch (e) {
      debugPrint('Error al adjuntar imagen en chat: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al adjuntar foto: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Paleta de diseño spotMarket según especificaciones
    final scaffoldBg = isDark
        ? const Color(0xFF141311)
        : const Color(0xFFF8F6F2);
    final surfaceBg = isDark
        ? const Color(0xFF23211E)
        : const Color(0xFFFFFFFF);
    final borderColor = isDark
        ? const Color(0xFF33302B)
        : const Color(0xFFEFECE6);
    final textPrimary = isDark
        ? const Color(0xFFF5F5F5)
        : const Color(0xFF1A1A1A);
    final textSecondary = isDark
        ? const Color(0xFFA8A39A)
        : const Color(0xFF78716C);
    const orangePrimary = Color(0xFFF05A24);

    // Tema DefaultChatTheme con color primario naranja (#F05A24) para los mensajes propios
    final ChatTheme chatTheme = isDark
        ? DarkChatTheme(
            primaryColor: orangePrimary,
            secondaryColor: const Color(0xFF2E2B27),
            backgroundColor: scaffoldBg,
            inputBackgroundColor: surfaceBg,
            inputTextColor: textPrimary,
            inputTextCursorColor: orangePrimary,
            inputBorderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
            sentMessageBodyTextStyle: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            receivedMessageBodyTextStyle: GoogleFonts.plusJakartaSans(
              color: textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            sendButtonIcon: const Icon(
              Icons.near_me_rounded,
              color: orangePrimary,
              size: 24,
            ),
            attachmentButtonIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, color: textSecondary, size: 22),
                const SizedBox(width: 4),
                Icon(Icons.camera_alt_outlined, color: textSecondary, size: 22),
              ],
            ),
            emptyChatPlaceholderTextStyle: GoogleFonts.plusJakartaSans(
              color: textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          )
        : DefaultChatTheme(
            primaryColor: orangePrimary,
            secondaryColor: const Color(0xFFEFECE6),
            backgroundColor: scaffoldBg,
            inputBackgroundColor: surfaceBg,
            inputTextColor: textPrimary,
            inputTextCursorColor: orangePrimary,
            inputBorderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
            sentMessageBodyTextStyle: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            receivedMessageBodyTextStyle: GoogleFonts.plusJakartaSans(
              color: textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
            sendButtonIcon: const Icon(
              Icons.near_me_rounded,
              color: orangePrimary,
              size: 24,
            ),
            attachmentButtonIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, color: textSecondary, size: 22),
                const SizedBox(width: 4),
                Icon(Icons.camera_alt_outlined, color: textSecondary, size: 22),
              ],
            ),
            emptyChatPlaceholderTextStyle: GoogleFonts.plusJakartaSans(
              color: textSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          );

    final chatRoomId = widget.claveChat ?? _claveChat;

    return Scaffold(
      backgroundColor: scaffoldBg,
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

            // 3. CUERPO DE CONVERSACIÓN / STREAM DE MENSAJES CON FLUTTER_CHAT_UI
            Expanded(
              child: _isLoadingChat
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: orangePrimary,
                        strokeWidth: 2.5,
                      ),
                    )
                  : StreamBuilder<List<Map<String, dynamic>>>(
                      stream: _streamMensajes(chatRoomId),
                      builder: (context, snapshot) {
                        final rawList = snapshot.data ?? [];
                        final hasUnreadFromOther = rawList.any((row) =>
                            row['clave_emisor']?.toString() != _currentUser.id &&
                            row['leido'] != true);
                        if (hasUnreadFromOther) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            _marcarMensajesComoLeidos();
                          });
                        }
                        // Mapeo de cada fila a 'types.TextMessage' o 'types.ImageMessage'
                        final messages = rawList.map((row) {
                          final id =
                              (row['num_consecutiva'] ??
                                      row['clave_mensaje'] ??
                                      UniqueKey().toString())
                                  .toString();
                          final emisorId = (row['clave_emisor'] ?? '').toString();
                          final isMe = emisorId == _currentUser.id;
                          final author = types.User(
                            id: emisorId,
                            firstName: isMe ? 'Tú' : _vendedorNombre,
                            imageUrl: isMe ? null : _vendedorFotoUrl,
                          );
                          final text = (row['contenido'] ?? '').toString();
                          final fechaStr = row['fecha_envio']?.toString();
                          final createdAt = fechaStr != null
                              ? (DateTime.tryParse(fechaStr)
                                        ?.millisecondsSinceEpoch ??
                                    DateTime.now().millisecondsSinceEpoch)
                              : DateTime.now().millisecondsSinceEpoch;

                          final urlAdjunto = row['url_adjunto']?.toString();
                          if (text.isEmpty &&
                              urlAdjunto != null &&
                              urlAdjunto.isNotEmpty) {
                            return types.ImageMessage(
                              id: id,
                              author: author,
                              name: 'Foto',
                              size: 0,
                              uri: urlAdjunto,
                              createdAt: createdAt,
                            );
                          }

                          return types.TextMessage(
                            id: id,
                            author: author,
                            text: text,
                            createdAt: createdAt,
                          );
                        }).toList();

                        return Chat(
                          messages: messages,
                          onSendPressed: _handleSendPressed,
                          user: _currentUser,
                          theme: chatTheme,
                          showUserAvatars: true,
                          emptyState: _buildEmptyState(textSecondary),
                          onAttachmentPressed: () =>
                              _seleccionarYEnviarFoto(ImageSource.camera),
                          inputOptions: const InputOptions(
                            sendButtonVisibilityMode:
                                SendButtonVisibilityMode.always,
                          ),
                          l10n: const ChatL10nEs(
                            inputPlaceholder: 'Escribe un mensaje...',
                            emptyChatPlaceholder: 'Inicia la conversación con el vendedor sobre este producto',
                          ),
                        );
                      },
                    ),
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
        border: Border(bottom: BorderSide(color: borderColor, width: 1)),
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
                backgroundColor: isDark
                    ? const Color(0xFF33302B)
                    : const Color(0xFFEDE9E3),
                backgroundImage:
                    (_vendedorFotoUrl != null &&
                        _vendedorFotoUrl!.startsWith('http'))
                    ? NetworkImage(_vendedorFotoUrl!)
                    : null,
                child:
                    (_vendedorFotoUrl == null ||
                        !_vendedorFotoUrl!.startsWith('http'))
                    ? Text(
                        _vendedorNombre.isNotEmpty
                            ? _vendedorNombre[0].toUpperCase()
                            : 'V',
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
                    border: Border.all(color: surfaceBg, width: 1.8),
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

          if (_canRateSeller)
            IconButton(
              tooltip: 'Calificar vendedor',
              onPressed: _isSubmittingRating ? null : _rateSeller,
              icon: const Icon(
                Icons.star_rate_rounded,
                color: Color(0xFFFFB300),
                size: 22,
              ),
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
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
                    color: isDark
                        ? const Color(0xFF2E2B27)
                        : const Color(0xFFEFECE6),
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1E3A2B)
                        : const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    'Activo',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF4ADE80)
                          : const Color(0xFF2E7D32),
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
}
