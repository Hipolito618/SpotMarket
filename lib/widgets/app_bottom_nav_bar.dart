import 'package:flutter/material.dart';
import '../core/controllers/business_mode_controller.dart';
import '../screens/chat/chats_list_screen.dart';
import '../screens/home/map_home_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/spots/add_spot_screen.dart';
import '../services/chat_service.dart';

/// Barra de navegación inferior unificada y reutilizable para spotMarket.
/// Se integra tanto en [MapHomeScreen] como en [ProfileScreen].
/// Cuenta con 5 accesos principales:
/// 0: Mapa
/// 1: Búsqueda
/// 2: Publicar Spot / Puesto (+)
/// 3: Chats con badge reactivo en tiempo real
/// 4: Perfil
class AppBottomNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<dynamic>? onSpotAdded;
  final VoidCallback? onSearchTap;

  /// Hook para pruebas unitarias que permite sobreescribir el contador del badge
  @visibleForTesting
  static int? mockUnreadCount;

  const AppBottomNavBar({
    super.key,
    required this.currentIndex,
    this.onSpotAdded,
    this.onSearchTap,
  });

  @override
  State<AppBottomNavBar> createState() => _AppBottomNavBarState();
}

class _AppBottomNavBarState extends State<AppBottomNavBar> {
  @override
  void initState() {
    super.initState();
    ChatService.obtenerStreamMensajesNoLeidos();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cardBg = isDark ? const Color(0xFF26231E) : Colors.white;
    final borderColor = isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC);
    final textSecondary = isDark ? const Color(0xFF9E9A90) : const Color(0xFF7A756D);
    const primaryColor = Color(0xFFF05A24);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        border: Border(top: BorderSide(color: borderColor, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(isDark ? 50 : 15),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // 1. Mapa
              _buildNavItem(
                index: 0,
                icon: Icons.map_outlined,
                activeIcon: Icons.map_rounded,
                primaryColor: primaryColor,
                textSecondary: textSecondary,
                onTap: () {
                  if (widget.currentIndex == 0) return;
                  if (Navigator.canPop(context)) {
                    Navigator.pop(context);
                  } else {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const MapHomeScreen()),
                    );
                  }
                },
              ),

              // 2. Búsqueda
              _buildNavItem(
                index: 1,
                icon: Icons.search_rounded,
                activeIcon: Icons.search_rounded,
                primaryColor: primaryColor,
                textSecondary: textSecondary,
                onTap: () {
                  if (widget.onSearchTap != null) {
                    widget.onSearchTap!();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: const Text(
                          'Búsqueda de productos y puestos en colonia.',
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
              ),

              // 3. Botón central flotante "+" (Agregar publicación)
              GestureDetector(
                onTap: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddSpotScreen()),
                  );
                  if (result != null && widget.onSpotAdded != null) {
                    widget.onSpotAdded!(result);
                  }
                },
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withAlpha(120),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),

              // 4. Chat con Badge en tiempo real
              ListenableBuilder(
                listenable: Listenable.merge([
                  BusinessModeController.instance,
                  ChatService.contadorNoLeidosNotifier,
                ]),
                builder: (context, _) {
                  final unreadCount = AppBottomNavBar.mockUnreadCount ??
                      ChatService.contadorNoLeidosNotifier.value;

                  return _buildNavItem(
                    index: 3,
                    icon: Icons.chat_bubble_outline,
                    activeIcon: Icons.chat_bubble,
                    badgeCount: unreadCount,
                    primaryColor: primaryColor,
                    textSecondary: textSecondary,
                    onTap: () {
                      if (widget.currentIndex == 3) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ChatsListScreen(),
                        ),
                      ).then((_) => ChatService.recargarContador());
                    },
                  );
                },
              ),

              // 5. Perfil
              _buildNavItem(
                index: 4,
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                primaryColor: primaryColor,
                textSecondary: textSecondary,
                onTap: () {
                  if (widget.currentIndex == 4) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProfileScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Elemento individual de navegación con soporte para Badge
  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required Color primaryColor,
    required Color textSecondary,
    required VoidCallback onTap,
    int badgeCount = 0,
  }) {
    final isSelected = widget.currentIndex == index;

    final iconWidget = Icon(
      isSelected ? activeIcon : icon,
      color: isSelected ? primaryColor : textSecondary,
      size: 26,
    );

    final content = badgeCount > 0
        ? Badge(
            backgroundColor: const Color(0xFFF05A24),
            label: Text(
              badgeCount > 99 ? '99+' : '$badgeCount',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            child: iconWidget,
          )
        : iconWidget;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: content,
      ),
    );
  }
}
