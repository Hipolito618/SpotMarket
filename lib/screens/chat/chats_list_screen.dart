import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/controllers/business_mode_controller.dart';
import '../../services/chat_service.dart';
import 'chat_screen.dart';

/// Pantalla que lista las conversaciones de spotMarket organizadas en dos pestañas:
/// - "Compradores": Chats donde el usuario es el vendedor (personas interesadas en mis spots).
/// - "Vendedores": Chats donde el usuario es el comprador (spots que quiero comprar).
class ChatsListScreen extends StatefulWidget {
  /// Hook para pruebas unitarias: simula el ID del usuario actual
  @visibleForTesting
  static String? mockCurrentUserId;

  /// Filtro opcional por spot (utilizado cuando el vendedor consulta los interesados de su spot)
  final dynamic claveSpotFiltro;

  /// Título opcional del spot filtrado para la cabecera
  final String? spotTituloFiltro;

  /// Pestaña inicial opcional (0 para Compradores, 1 para Vendedores)
  final int? initialTabIndex;

  const ChatsListScreen({
    super.key,
    this.claveSpotFiltro,
    this.spotTituloFiltro,
    this.initialTabIndex,
  });

  @override
  State<ChatsListScreen> createState() => _ChatsListScreenState();
}

class _ChatsListScreenState extends State<ChatsListScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _chats = [];

  String get _currentUserId {
    if (ChatsListScreen.mockCurrentUserId != null) {
      return ChatsListScreen.mockCurrentUserId!;
    }
    if (ChatService.isSupabaseInitialized) {
      return ChatService.client.auth.currentUser?.id ??
          '00000000-0000-0000-0000-000000000000';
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

  bool _esChatComprador(Map<String, dynamic> chat) {
    // El usuario actual es el vendedor -> el otro participante es el comprador
    final vendedorId = chat['clave_vendedor']?.toString().toLowerCase().trim();
    final uid = _currentUserId.toLowerCase().trim();
    if (vendedorId != null && vendedorId.isNotEmpty) {
      if (vendedorId == uid) return true;
      if (uid == 'usuario_actual_local' &&
          (vendedorId == 'user_me' || vendedorId == 'usuario_vendedor_demo')) {
        return true;
      }
    }
    return chat['comprador'] != null && chat['vendedor'] == null;
  }

  bool _esChatVendedor(Map<String, dynamic> chat) {
    // El usuario actual es el comprador -> el otro participante es el vendedor
    final compradorId = chat['clave_comprador']?.toString().toLowerCase().trim();
    final uid = _currentUserId.toLowerCase().trim();
    if (compradorId != null && compradorId.isNotEmpty) {
      if (compradorId == uid) return true;
      if (uid == 'usuario_actual_local' &&
          (compradorId == 'user_me' || compradorId == 'usuario_comprador_demo')) {
        return true;
      }
    }
    return chat['vendedor'] != null && chat['comprador'] == null;
  }

  List<Map<String, dynamic>> get _compradoresChats {
    return _chats.where((chat) {
      if (!_esChatComprador(chat)) return false;
      // En modo personal, filtrar publicaciones que sean locales comerciales (pertenecen a la vista del puesto)
      if (!BusinessModeController.instance.esModoPuesto) {
        final spot = chat['spot'] as Map<String, dynamic>?;
        if (spot != null && (spot['es_local'] == true || spot['Es_local'] == true)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  List<Map<String, dynamic>> get _vendedoresChats {
    return _chats.where((chat) {
      if (_esChatVendedor(chat)) return true;
      if (!_esChatComprador(chat) && chat['vendedor'] != null) return true;
      return false;
    }).toList();
  }

  int get _computedInitialIndex {
    if (widget.initialTabIndex != null) {
      return widget.initialTabIndex!.clamp(0, 1);
    }
    if (widget.claveSpotFiltro != null) {
      return 0;
    }
    if (_compradoresChats.isEmpty && _vendedoresChats.isNotEmpty) {
      return 1;
    }
    return 0;
  }

  Future<void> _confirmarYEliminarChat(
      BuildContext context, Map<String, dynamic> chat) async {
    final chatId = chat['clave_chat'];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        final textPrimary =
            isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A);
        final textSecondary =
            isDark ? const Color(0xFFA8A39A) : const Color(0xFF78716C);

        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF23211E) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            '¿Cerrar conversación?',
            style: GoogleFonts.rubik(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          content: Text(
            'Se eliminará el historial de mensajes.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(
                'Cancelar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(dialogCtx, true),
              child: Text(
                'Eliminar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _eliminarChat(chatId);
    }
  }

  Future<void> _eliminarChat(dynamic claveChat) async {
    try {
      if (ChatService.isSupabaseInitialized) {
        // Elimina mensajes hijos primero (FK mensaje_clave_chat_fkey), luego el chat
        await ChatService.client
            .from('mensaje')
            .delete()
            .eq('clave_chat', claveChat);
        await ChatService.client.from('chat').delete().eq('clave_chat', claveChat);
      } else {
        await ChatService.eliminarChat(claveChat);
      }

      if (!mounted) return;
      setState(() {
        _chats.removeWhere((c) => c['clave_chat'] == claveChat);
      });
      ChatService.recargarContador();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Conversación cerrada y eliminada'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('Error al eliminar conversación: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('No se pudo eliminar la conversación: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final scaffoldBg =
        isDark ? const Color(0xFF141311) : const Color(0xFFF8F6F2);
    final surfaceBg =
        isDark ? const Color(0xFF23211E) : const Color(0xFFFFFFFF);
    final borderColor =
        isDark ? const Color(0xFF33302B) : const Color(0xFFEFECE6);
    final textPrimary =
        isDark ? const Color(0xFFF5F5F5) : const Color(0xFF1A1A1A);
    final textSecondary =
        isDark ? const Color(0xFFA8A39A) : const Color(0xFF78716C);
    const orangePrimary = Color(0xFFF05A24);

    final esModoPuesto = BusinessModeController.instance.esModoPuesto;
    final puestoActivo = BusinessModeController.instance.puestoActivo;

    // Modo "Perfil de Puesto": muestra ÚNICAMENTE los chats de ventas del puesto
    if (esModoPuesto) {
      final puestoSpotId = puestoActivo?['clave_spot']?.toString();
      final ventasPuestoChats = _chats.where((chat) {
        if (!_esChatComprador(chat)) return false;
        if (puestoSpotId != null && puestoSpotId.isNotEmpty) {
          return chat['clave_spot']?.toString() == puestoSpotId;
        }
        return true;
      }).toList();

      final puestoTitulo = puestoActivo?['titulo']?.toString() ?? 'Mi Puesto';

      return Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: surfaceBg,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.chevron_left_rounded, size: 28, color: textPrimary),
            onPressed: () => Navigator.pop(context),
          ),
          title: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chats de Ventas',
                style: GoogleFonts.rubik(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              Text(
                puestoTitulo,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: orangePrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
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
            : _buildTabList(
                chats: ventasPuestoChats,
                isTabCompradores: true,
                isDark: isDark,
                surfaceBg: surfaceBg,
                borderColor: borderColor,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                orangePrimary: orangePrimary,
              ),
      );
    }

    final title = widget.claveSpotFiltro != null
        ? (widget.spotTituloFiltro != null
            ? 'Interesados: ${widget.spotTituloFiltro}'
            : 'Mensajes de interesados')
        : 'Bandeja de Entrada';

    return DefaultTabController(
      key: ValueKey('tab_ctrl_${_computedInitialIndex}_${_chats.length}'),
      length: 2,
      initialIndex: _computedInitialIndex,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: surfaceBg,
          elevation: 0,
          leading: IconButton(
            icon:
                Icon(Icons.chevron_left_rounded, size: 28, color: textPrimary),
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
          actions: [
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: textPrimary, size: 22),
              onPressed: _cargarChats,
            ),
          ],
          bottom: TabBar(
            indicatorColor: orangePrimary,
            indicatorWeight: 3,
            indicatorSize: TabBarIndicatorSize.tab,
            labelColor: orangePrimary,
            unselectedLabelColor: textSecondary,
            labelStyle: GoogleFonts.rubik(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: GoogleFonts.rubik(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            tabs: [
              Tab(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.storefront_outlined, size: 18),
                    const SizedBox(width: 8),
                    const Text('Compradores'),
                    if (_compradoresChats.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _buildBadge(_compradoresChats.length, orangePrimary),
                    ],
                  ],
                ),
              ),
              Tab(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.shopping_bag_outlined, size: 18),
                    const SizedBox(width: 8),
                    const Text('Vendedores'),
                    if (_vendedoresChats.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      _buildBadge(_vendedoresChats.length, orangePrimary),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(
                child: CircularProgressIndicator(
                  color: orangePrimary,
                  strokeWidth: 2.5,
                ),
              )
            : TabBarView(
                children: [
                  // Pestaña 1: "Compradores" (chats donde el usuario actual vende)
                  _buildTabList(
                    chats: _compradoresChats,
                    isTabCompradores: true,
                    isDark: isDark,
                    surfaceBg: surfaceBg,
                    borderColor: borderColor,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    orangePrimary: orangePrimary,
                  ),

                  // Pestaña 2: "Vendedores" (chats donde el usuario actual compra)
                  _buildTabList(
                    chats: _vendedoresChats,
                    isTabCompradores: false,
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

  Widget _buildBadge(int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: GoogleFonts.rubik(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  /// Lista representativa de conversaciones para una pestaña
  Widget _buildTabList({
    required List<Map<String, dynamic>> chats,
    required bool isTabCompradores,
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    if (chats.isEmpty) {
      return _buildEmptyState(
        isTabCompradores: isTabCompradores,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        orangePrimary: orangePrimary,
      );
    }

    return RefreshIndicator(
      color: orangePrimary,
      onRefresh: _cargarChats,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        itemCount: chats.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final chat = chats[index];
          return Dismissible(
            key: Key('chat_${chat['clave_chat']}'),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) async {
              await _confirmarYEliminarChat(context, chat);
              return false; // El estado se actualiza dentro de _eliminarChat
            },
            background: Container(
              margin: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626),
                borderRadius: BorderRadius.circular(16),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.delete_outline_rounded,
                      color: Colors.white, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'Eliminar',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            child: _buildChatCard(
              chat: chat,
              isTabCompradores: isTabCompradores,
              isDark: isDark,
              surfaceBg: surfaceBg,
              borderColor: borderColor,
              textPrimary: textPrimary,
              textSecondary: textSecondary,
              orangePrimary: orangePrimary,
            ),
          );
        },
      ),
    );
  }

  /// Tarjeta representativa de cada conversación
  Widget _buildChatCard({
    required Map<String, dynamic> chat,
    required bool isTabCompradores,
    required bool isDark,
    required Color surfaceBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    // Obtener los datos del otro participante según la pestaña
    final otherMap = (isTabCompradores
            ? (chat['comprador'] ?? chat['vendedor'])
            : (chat['vendedor'] ?? chat['comprador']))
        as Map<String, dynamic>?;

    final otherName = otherMap?['nombre_usuario']?.toString() ??
        (isTabCompradores ? 'Comprador interesado' : 'Vendedor');
    final otherAvatar = otherMap?['foto_perfil']?.toString();
    final otherTag = isTabCompradores ? 'Comprador' : 'Vendedor';

    // Obtener detalles del spot relacionado
    final spotMap = chat['spot'] as Map<String, dynamic>?;
    final isLocalSpot = spotMap != null && (spotMap['es_local'] == true || spotMap['Es_local'] == true);

    final puestoActivo = BusinessModeController.instance.puestoActivo;
    final spotTitle = (BusinessModeController.instance.esModoPuesto && puestoActivo != null)
        ? (puestoActivo['titulo']?.toString() ?? 'Mi Puesto')
        : (spotMap?['titulo']?.toString() ?? 'Artículo en spotMarket');
    final spotPrice = spotMap?['precio'] != null
        ? (spotMap?['precio'] as num).toDouble()
        : 40.0;

    String? spotFotoUrl = (spotMap?['foto_url'] ?? spotMap?['Foto_url'])?.toString();
    if (spotFotoUrl == null || spotFotoUrl.isEmpty) {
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
    }

    // Identidad comercial para vendedores que son locales
    final displayName = (!isTabCompradores && isLocalSpot)
        ? (spotMap['titulo']?.toString() ?? otherName)
        : otherName;
    final displayAvatar = (!isTabCompradores && isLocalSpot)
        ? (spotFotoUrl ?? otherAvatar)
        : otherAvatar;
    final displayTag = (!isTabCompradores && isLocalSpot)
        ? 'Local'
        : otherTag;

    // Extraer el último mensaje
    String lastMessageSnippet = 'Toca para abrir la conversación';
    String timeSnippet = '';
    bool hasUnread = false;

    final mensajes = chat['mensaje'] as List<dynamic>?;
    if (mensajes != null && mensajes.isNotEmpty) {
      final lastMsg = mensajes.last as Map<String, dynamic>;
      final contenido = (lastMsg['contenido'] ?? '').toString();
      final tieneAdjunto = lastMsg['url_adjunto'] != null &&
          lastMsg['url_adjunto'].toString().isNotEmpty;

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
            final resolvedVendedorNombre = isTabCompradores
                ? otherName
                : (isLocalSpot ? (spotMap['titulo']?.toString() ?? otherName) : otherName);
            final resolvedVendedorFoto = isTabCompradores
                ? otherAvatar
                : (isLocalSpot ? (spotFotoUrl ?? otherAvatar) : otherAvatar);
            final resolvedVendedorRol = isTabCompradores
                ? 'Comprador'
                : (isLocalSpot ? 'Local' : 'Vendedor');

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
                  vendedorNombre: resolvedVendedorNombre,
                  vendedorFotoUrl: resolvedVendedorFoto,
                  vendedorRol: resolvedVendedorRol,
                ),
              ),
            ).then((_) {
              _cargarChats();
              ChatService.recargarContador();
            });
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
                      backgroundColor: isDark
                          ? const Color(0xFF33302B)
                          : const Color(0xFFEDE9E3),
                      backgroundImage: (displayAvatar != null &&
                              displayAvatar.startsWith('http'))
                          ? NetworkImage(displayAvatar)
                          : null,
                      child: (displayAvatar == null ||
                              !displayAvatar.startsWith('http'))
                          ? Text(
                              displayName.isNotEmpty
                                  ? displayName[0].toUpperCase()
                                  : 'U',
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
                              displayName,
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
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isTabCompradores
                                  ? const Color(0xFF22C55E).withAlpha(20)
                                  : (isLocalSpot
                                      ? const Color(0xFF10B981).withAlpha(20)
                                      : orangePrimary.withAlpha(20)),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              displayTag,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: isTabCompradores
                                    ? const Color(0xFF16A34A)
                                    : (isLocalSpot
                                        ? const Color(0xFF059669)
                                        : orangePrimary),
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
                                fontWeight: hasUnread
                                    ? FontWeight.w700
                                    : FontWeight.w400,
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
                    width: 40,
                    height: 40,
                    color: isDark
                        ? const Color(0xFF2D2A26)
                        : const Color(0xFFEDE9E3),
                    child: (spotFotoUrl != null &&
                            spotFotoUrl.startsWith('http'))
                        ? Image.network(
                            spotFotoUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.shopping_bag_outlined,
                              size: 18,
                              color: textSecondary,
                            ),
                          )
                        : Icon(
                            Icons.shopping_bag_outlined,
                            size: 18,
                            color: textSecondary,
                          ),
                  ),
                ),

                const SizedBox(width: 4),

                // Botón de eliminar / cerrar conversación
                IconButton(
                  tooltip: 'Cerrar conversación',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: textSecondary.withAlpha(190),
                  ),
                  onPressed: () => _confirmarYEliminarChat(context, chat),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Estado visual cuando no hay conversaciones en la pestaña
  Widget _buildEmptyState({
    required bool isTabCompradores,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    final esModoPuesto = BusinessModeController.instance.esModoPuesto;
    final title = esModoPuesto
        ? 'Aún no tienes mensajes de clientes'
        : (isTabCompradores
            ? (widget.claveSpotFiltro != null
                ? 'Aún no hay mensajes para este spot'
                : 'Aún no tienes mensajes de compradores')
            : 'Aún no has contactado a ningún vendedor');

    final description = esModoPuesto
        ? 'Cuando un cliente interesado en tu puesto te envíe un mensaje, aparecerá aquí.'
        : (isTabCompradores
            ? (widget.claveSpotFiltro != null
                ? 'Cuando un comprador interesado te envíe un mensaje, aparecerá aquí para que puedas responderle.'
                : 'Cuando alguien se interese en tus spots publicados y te escriba, sus mensajes aparecerán en esta pestaña.')
            : 'Explora spots en el mapa y pulsa "Acordar punto de entrega" para contactar al vendedor e iniciar una conversación.');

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
                isTabCompradores
                    ? Icons.storefront_outlined
                    : Icons.shopping_bag_outlined,
                color: orangePrimary,
                size: 34,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.rubik(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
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
