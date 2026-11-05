import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/chat_service.dart';
import 'chat_screen.dart';

/// Pantalla que lista las conversaciones de spotMarket donde participa el usuario
/// ya sea como comprador o vendedor, con soporte para filtrado por spot específico.
class ChatsListScreen extends StatefulWidget {
  /// Filtro opcional por spot (utilizado cuando el vendedor consulta los interesados de su spot)
  final dynamic claveSpotFiltro;

  /// Título opcional del spot filtrado para la cabecera
  final String? spotTituloFiltro;

  const ChatsListScreen({
    super.key,
    this.claveSpotFiltro,
    this.spotTituloFiltro,
  });

  @override
  State<ChatsListScreen> createState() => _ChatsListScreenState();
}

class _ChatsListScreenState extends State<ChatsListScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _chats = [];

  String get _currentUserId {
    if (ChatService.isSupabaseInitialized) {
      return ChatService.client.auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000';
    }
    return 'usuario_actual_local';
  }

  @override
  void initState() {
    super.initState();
    _cargarChats();
  }

  Future<void> _cargarChats() async {
    setState(() => _isLoading = true);
    try {
      final results = await ChatService.obtenerChatsUsuario(
        userId: _currentUserId,
        claveSpotFiltro: widget.claveSpotFiltro,
      );
      if (!mounted) return;
      setState(() {
        _chats = results;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error al cargar chats: $e');
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final scaffoldBg = isDark ? const Color(0xFF141311) : const Color(0xFFF8F6F2);
    final surfaceBg = isDark ? const Color(0xFF23211E) : const Color(0xFFFFFFFF);
    final borderColor = isDark ? const Color(0xFF33302B) : const Color(0xFFEFECE6);
    final textPrimary = isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A);
    final textSecondary = isDark ? const Color(0xFFA8A39A) : const Color(0xFF78716C);
    const orangePrimary = Color(0xFFF05A24);

    final title = widget.claveSpotFiltro != null
        ? (widget.spotTituloFiltro != null ? 'Interesados: ${widget.spotTituloFiltro}' : 'Mensajes de interesados')
        : 'Bandeja de Entrada';

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: surfaceBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.chevron_left_rounded, size: 28, color: textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          title,
          style: GoogleFonts.rubik(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: textPrimary,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: borderColor, height: 1),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: textPrimary, size: 22),
            onPressed: _cargarChats,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: orangePrimary,
                strokeWidth: 2.5,
              ),
            )
          : _chats.isEmpty
              ? _buildEmptyState(textPrimary, textSecondary, orangePrimary)
              : RefreshIndicator(
                  color: orangePrimary,
                  onRefresh: _cargarChats,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: _chats.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final chat = _chats[index];
                      return _buildChatCard(
                        chat: chat,
                        isDark: isDark,
                        surfaceBg: surfaceBg,
                        borderColor: borderColor,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        orangePrimary: orangePrimary,
                      );
                    },
                  ),
                ),
    );
  }

  /// Tarjeta representativa de cada conversación
  Widget _buildChatCard({
    required Map<String, dynamic> chat,
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    final vendedorId = chat['clave_vendedor']?.toString() ?? '';
    final bool isUserSeller = (vendedorId.isNotEmpty && vendedorId.toLowerCase() == _currentUserId.toLowerCase()) ||
        (chat['comprador'] != null && chat['vendedor'] == null);

    // Obtener los datos del otro participante (comprador o vendedor)
    final otherMap = (isUserSeller ? (chat['comprador'] ?? chat['vendedor']) : (chat['vendedor'] ?? chat['comprador'])) as Map<String, dynamic>?;
    final otherName = otherMap?['nombre_usuario']?.toString() ??
        (isUserSeller ? 'Comprador interesado' : 'Vendedor');
    final otherAvatar = otherMap?['foto_perfil']?.toString();
    final otherTag = isUserSeller ? 'Interesado' : 'Vendedor';

    // Obtener detalles del spot relacionado
    final spotMap = chat['spot'] as Map<String, dynamic>?;
    final spotTitle = spotMap?['titulo']?.toString() ?? 'Artículo en spotMarket';
    final spotPrice = spotMap?['precio'] != null
        ? (spotMap?['precio'] as num).toDouble()
        : 40.0;

    String? spotFotoUrl;
    final fotos = spotMap?['foto_spot'] as List<dynamic>?;
    if (fotos != null && fotos.isNotEmpty) {
      for (final f in fotos) {
        if (f is Map) {
          if (f['es_portada'] == true && f['url_foto'] != null) {
            spotFotoUrl = f['url_foto'].toString();
            break;
          }
          spotFotoUrl ??= f['url_foto']?.toString();
        }
      }
    }

    // Extraer el último mensaje
    String lastMessageSnippet = 'Toca para abrir la conversación';
    String timeSnippet = '';
    bool hasUnread = false;

    final mensajes = chat['mensaje'] as List<dynamic>?;
    if (mensajes != null && mensajes.isNotEmpty) {
      final lastMsg = mensajes.last as Map<String, dynamic>;
      final contenido = (lastMsg['contenido'] ?? '').toString();
      final tieneAdjunto = lastMsg['url_adjunto'] != null && lastMsg['url_adjunto'].toString().isNotEmpty;

      if (contenido.isNotEmpty) {
        lastMessageSnippet = contenido;
      } else if (tieneAdjunto) {
        lastMessageSnippet = '📷 [Foto adjunta]';
      }

      final rawDate = lastMsg['fecha_envio']?.toString();
      if (rawDate != null) {
        final dt = DateTime.tryParse(rawDate)?.toLocal();
        if (dt != null) {
          final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
          final minute = dt.minute.toString().padLeft(2, '0');
          final period = dt.hour >= 12 ? 'PM' : 'AM';
          timeSnippet = '$hour:$minute $period';
        }
      }

      final isMine = lastMsg['clave_emisor']?.toString() == _currentUserId;
      hasUnread = !isMine && lastMsg['leido'] != true;
    }

    return Container(
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(16),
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
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChatScreen(
                  claveChat: chat['clave_chat'],
                  claveSpot: chat['clave_spot'],
                  claveVendedor: chat['clave_vendedor'],
                  spotTitulo: spotTitle,
                  spotPrecio: spotPrice,
                  spotFotoUrl: spotFotoUrl,
                  vendedorNombre: isUserSeller ? null : otherName,
                  vendedorFotoUrl: isUserSeller ? null : otherAvatar,
                  vendedorRol: isUserSeller ? 'Vecino' : 'Vendedor',
                ),
              ),
            ).then((_) => _cargarChats());
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Avatar con estado activo
                Stack(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: isDark ? const Color(0xFF33302B) : const Color(0xFFEDE9E3),
                      backgroundImage: (otherAvatar != null && otherAvatar.startsWith('http'))
                          ? NetworkImage(otherAvatar)
                          : null,
                      child: (otherAvatar == null || !otherAvatar.startsWith('http'))
                          ? Text(
                              otherName.isNotEmpty ? otherName[0].toUpperCase() : 'U',
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                                fontSize: 18,
                                color: textPrimary,
                              ),
                            )
                          : null,
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: surfaceBg,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(width: 12),

                // Contenido central: Nombre, etiqueta y último mensaje
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              otherName,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isUserSeller
                                  ? orangePrimary.withAlpha(20)
                                  : const Color(0xFF22C55E).withAlpha(20),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              otherTag,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isUserSeller ? orangePrimary : const Color(0xFF16A34A),
                              ),
                            ),
                          ),
                          if (timeSnippet.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              timeSnippet,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 3),

                      // Título del Spot relacionado
                      Row(
                        children: [
                          Icon(
                            Icons.storefront_outlined,
                            size: 13,
                            color: orangePrimary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '$spotTitle • \$${spotPrice.toStringAsFixed(0)}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: orangePrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 3),

                      // Snippet del mensaje
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              lastMessageSnippet,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w400,
                                color: hasUnread ? textPrimary : textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (hasUnread)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(left: 6),
                              decoration: BoxDecoration(
                                color: orangePrimary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 8),

                // Miniatura del Spot
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 42,
                    height: 42,
                    color: isDark ? const Color(0xFF2D2A26) : const Color(0xFFEDE9E3),
                    child: (spotFotoUrl != null && spotFotoUrl.startsWith('http'))
                        ? Image.network(
                            spotFotoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.shopping_bag_outlined,
                              size: 20,
                              color: textSecondary,
                            ),
                          )
                        : Icon(
                            Icons.shopping_bag_outlined,
                            size: 20,
                            color: textSecondary,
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

  /// Estado visual cuando no hay conversaciones
  Widget _buildEmptyState(Color textPrimary, Color textSecondary, Color orangePrimary) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: orangePrimary.withAlpha(20),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.forum_outlined,
                color: orangePrimary,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              widget.claveSpotFiltro != null
                  ? 'Aún no hay mensajes para este spot'
                  : 'Aún no tienes conversaciones',
              textAlign: TextAlign.center,
              style: GoogleFonts.rubik(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.claveSpotFiltro != null
                  ? 'Cuando un comprador interesado te envíe un mensaje, aparecerá aquí para que puedas responderle.'
                  : 'Cuando contactes a un vendedor o recibas mensajes de compradores interesados, tus conversaciones aparecerán aquí.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13.5,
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
