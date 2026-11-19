import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/controllers/theme_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../services/reporte_service.dart';
import '../../services/user_service.dart';
import '../chat/chat_screen.dart';

/// Panel de Moderación exclusivo para el 3er Rol (Administrador) de SpotMarket
class PanelModeracionScreen extends StatefulWidget {
  final UserProfileData? usuarioActual;

  const PanelModeracionScreen({super.key, this.usuarioActual});

  @override
  State<PanelModeracionScreen> createState() => _PanelModeracionScreenState();
}

class _PanelModeracionScreenState extends State<PanelModeracionScreen> {
  bool _isLoading = true;
  UserProfileData? _perfil;
  List<Map<String, dynamic>> _reportes = [];
  String _filtroActivo = 'pendiente'; // 'pendiente', 'resuelto', 'descartado', 'todos'

  @override
  void initState() {
    super.initState();
    _perfil = widget.usuarioActual;
    _inicializarPanel();
  }

  Future<void> _inicializarPanel() async {
    setState(() => _isLoading = true);
    if (_perfil == null) {
      try {
        _perfil = await UserService.obtenerPerfil();
      } catch (_) {}
    }

    // Si el usuario es administrador o para demo offline
    await _cargarReportes();
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _cargarReportes() async {
    try {
      final lista = await ReporteService.obtenerReportes();
      if (mounted) {
        setState(() {
          _reportes = lista;
        });
      }
    } catch (e) {
      debugPrint('Error al cargar reportes: $e');
    }
  }

  bool get _esAdmin {
    if (_perfil != null) {
      return _perfil!.esAdmin;
    }
    return false;
  }

  List<Map<String, dynamic>> get _reportesFiltrados {
    if (_filtroActivo == 'todos') return _reportes;
    return _reportes.where((r) => (r['estado'] ?? 'pendiente') == _filtroActivo).toList();
  }

  int get _totalPendientes =>
      _reportes.where((r) => (r['estado'] ?? 'pendiente') == 'pendiente').length;

  int get _totalResueltos =>
      _reportes.where((r) => r['estado'] == 'resuelto').length;

  Future<void> _cambiarEstadoReporte(dynamic claveReporte, String nuevoEstado) async {
    try {
      await ReporteService.actualizarEstadoReporte(
        claveReporte: claveReporte,
        nuevoEstado: nuevoEstado,
      );
      await _cargarReportes();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nuevoEstado == 'resuelto'
                ? 'Reporte marcado como resuelto.'
                : 'Reporte descartado.',
          ),
          backgroundColor: nuevoEstado == 'resuelto' ? const Color(0xFF1B7F4B) : const Color(0xFF5F6368),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al actualizar reporte: $e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  Future<void> _confirmarSuspension(Map<String, dynamic> reporte) async {
    final reportado = reporte['reportado'] as Map<String, dynamic>?;
    final nombreReportado = reportado?['nombre_usuario']?.toString() ?? 'este usuario';
    final claveReportado = (reportado?['clave_usuario'] ?? reporte['clave_reportado'])?.toString();

    if (claveReportado == null || claveReportado.isEmpty) return;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 26),
            SizedBox(width: 8),
            Text('Suspender cuenta'),
          ],
        ),
        content: Text(
          '¿Estás seguro de suspender la cuenta de $nombreReportado? El usuario no podrá iniciar sesión ni publicar en SpotMarket.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Suspender'),
          ),
        ],
      ),
    );

    if (confirmar == true && mounted) {
      try {
        await ReporteService.suspenderUsuario(claveUsuario: claveReportado);
        await ReporteService.actualizarEstadoReporte(
          claveReporte: reporte['clave_reporte'],
          nuevoEstado: 'resuelto',
        );
        await _cargarReportes();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('La cuenta de $nombreReportado ha sido suspendida.'),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al suspender usuario: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeController.instance.isDarkMode;
    final scaffoldBg = isDark ? AppColors.darkScaffold : const Color(0xFFF8F9FA);
    final cardBg = isDark ? AppColors.darkSurface : Colors.white;
    final borderColor = isDark ? AppColors.darkBorder : const Color(0xFFE5E7EB);
    final textPrimary = isDark ? AppColors.darkTextPrimary : const Color(0xFF1F2937);
    final textSecondary = isDark ? AppColors.darkTextSecondary : const Color(0xFF6B7280);
    const orangePrimary = Color(0xFFF05A24);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Panel de Moderación',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFCE4EC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF8BBD0)),
              ),
              child: Text(
                'ADMIN',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFD81B60),
                ),
              ),
            ),
          ],
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: borderColor, height: 1),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: orangePrimary,
                strokeWidth: 2.5,
              ),
            )
          : !_esAdmin
              ? _buildAccessDenied(
                  scaffoldBg: scaffoldBg,
                  cardBg: cardBg,
                  borderColor: borderColor,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  orangePrimary: orangePrimary,
                )
              : RefreshIndicator(
                  color: orangePrimary,
                  onRefresh: _cargarReportes,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Métricas clave
                        _buildMetricsRow(
                          cardBg: cardBg,
                          borderColor: borderColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                          orangePrimary: orangePrimary,
                        ),

                        const SizedBox(height: 20),

                        // Selector de filtros
                        _buildFilterChips(
                          isDark: isDark,
                          orangePrimary: orangePrimary,
                          borderColor: borderColor,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),

                        const SizedBox(height: 16),

                        // Lista de reportes
                        Text(
                          'Reportes (${_reportesFiltrados.length})',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),

                        const SizedBox(height: 10),

                        if (_reportesFiltrados.isEmpty)
                          _buildEmptyState(
                            cardBg: cardBg,
                            borderColor: borderColor,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _reportesFiltrados.length,
                            separatorBuilder: (_, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final rep = _reportesFiltrados[index];
                              return _buildReportCard(
                                reporte: rep,
                                cardBg: cardBg,
                                borderColor: borderColor,
                                textPrimary: textPrimary,
                                textSecondary: textSecondary,
                                orangePrimary: orangePrimary,
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
    );
  }

  /// Vista de acceso denegado para usuarios sin rol Administrador
  Widget _buildAccessDenied({
    required Color scaffoldBg,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shield_outlined,
                  color: Colors.redAccent,
                  size: 34,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Acceso denegado',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Se requieren permisos de Administrador para acceder al Panel de Moderación de SpotMarket.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w400,
                  color: textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Volver a mi perfil'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: orangePrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Métricas rápidas de moderación
  Widget _buildMetricsRow({
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    return Row(
      children: [
        Expanded(
          child: _buildMetricTile(
            titulo: 'Total',
            valor: _reportes.length.toString(),
            icono: Icons.flag_rounded,
            colorIcono: Colors.blueAccent,
            cardBg: cardBg,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMetricTile(
            titulo: 'Pendientes',
            valor: _totalPendientes.toString(),
            icono: Icons.pending_actions_rounded,
            colorIcono: orangePrimary,
            cardBg: cardBg,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildMetricTile(
            titulo: 'Resueltos',
            valor: _totalResueltos.toString(),
            icono: Icons.check_circle_outline_rounded,
            colorIcono: const Color(0xFF1B7F4B),
            cardBg: cardBg,
            borderColor: borderColor,
            textPrimary: textPrimary,
            textSecondary: textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricTile({
    required String titulo,
    required String valor,
    required IconData icono,
    required Color colorIcono,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                titulo,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
              Icon(icono, size: 16, color: colorIcono),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            valor,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips({
    required bool isDark,
    required Color orangePrimary,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final opciones = [
      {'clave': 'pendiente', 'etiqueta': 'Pendientes'},
      {'clave': 'resuelto', 'etiqueta': 'Resueltos'},
      {'clave': 'descartado', 'etiqueta': 'Descartados'},
      {'clave': 'todos', 'etiqueta': 'Todos'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: opciones.map((op) {
          final isSelected = _filtroActivo == op['clave'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                op['etiqueta']!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : textSecondary,
                ),
              ),
              selected: isSelected,
              selectedColor: orangePrimary,
              backgroundColor: isDark ? const Color(0xFF2E2B27) : const Color(0xFFF3F4F6),
              side: BorderSide(
                color: isSelected ? orangePrimary : borderColor,
              ),
              onSelected: (val) {
                if (val) {
                  setState(() => _filtroActivo = op['clave']!);
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildEmptyState({
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Icon(Icons.shield_moon_outlined, size: 48, color: textSecondary.withValues(alpha: 0.5)),
          const SizedBox(height: 12),
          Text(
            'Bandeja de moderación limpia',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'No hay reportes en la categoría "$_filtroActivo".',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportCard({
    required Map<String, dynamic> reporte,
    required Color cardBg,
    required Color borderColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color orangePrimary,
  }) {
    final estado = (reporte['estado'] ?? 'pendiente').toString();
    final motivo = (reporte['motivo'] ?? 'Reporte de conversación').toString();
    final detalles = (reporte['detalles'] ?? '').toString();
    final reportante = reporte['reportante'] as Map<String, dynamic>?;
    final reportado = reporte['reportado'] as Map<String, dynamic>?;
    final chat = reporte['chat'] as Map<String, dynamic>?;
    final spot = chat?['spot'] as Map<String, dynamic>?;

    final nombreReportante = reportante?['nombre_usuario']?.toString() ?? 'Usuario reportante';
    final nombreReportado = reportado?['nombre_usuario']?.toString() ?? 'Usuario reportado';
    final spotTitulo = spot?['titulo']?.toString() ?? 'Spot en conversación';

    Color estadoBg;
    Color estadoText;
    if (estado == 'resuelto') {
      estadoBg = const Color(0xFFE8F5E9);
      estadoText = const Color(0xFF1B7F4B);
    } else if (estado == 'descartado') {
      estadoBg = const Color(0xFFF3F4F6);
      estadoText = const Color(0xFF6B7280);
    } else {
      estadoBg = const Color(0xFFFFF3EE);
      estadoText = orangePrimary;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera: Motivo y Badge de Estado
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.report_problem_rounded, color: Colors.amber, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  motivo,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: estadoBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  estado.toUpperCase(),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: estadoText,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Participantes
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ThemeController.instance.isDarkMode ? const Color(0xFF272420) : const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.person_outline, size: 16, color: Colors.blueAccent),
                    const SizedBox(width: 6),
                    Text(
                      'Reportante: ',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        nombreReportante,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.person_off_outlined, size: 16, color: Colors.redAccent),
                    const SizedBox(width: 6),
                    Text(
                      'Reportado: ',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        nombreReportado,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (spot != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.storefront_outlined, size: 16, color: Color(0xFFD97706)),
                      const SizedBox(width: 6),
                      Text(
                        'Publicación: ',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          spotTitulo,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          if (detalles.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Detalles:',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detalles,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: textPrimary,
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Botones de acción del Moderador
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Botón: Ver chat
              OutlinedButton.icon(
                onPressed: () {
                  final claveChat = reporte['clave_chat'];
                  if (claveChat != null) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          claveChat: claveChat,
                          vendedorNombre: nombreReportado,
                        ),
                      ),
                    );
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Identificador de chat no disponible.')),
                    );
                  }
                },
                icon: const Icon(Icons.chat_bubble_outline, size: 15),
                label: const Text('Ver chat'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),

              if (estado == 'pendiente') ...[
                // Botón: Resolver reporte
                ElevatedButton.icon(
                  onPressed: () => _cambiarEstadoReporte(reporte['clave_reporte'], 'resuelto'),
                  icon: const Icon(Icons.check_circle_outline, size: 15),
                  label: const Text('Resolver'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B7F4B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),

                // Botón: Descartar reporte
                OutlinedButton.icon(
                  onPressed: () => _cambiarEstadoReporte(reporte['clave_reporte'], 'descartado'),
                  icon: const Icon(Icons.close_rounded, size: 15),
                  label: const Text('Descartar'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                ),

                // Botón: Suspender usuario reportado
                TextButton.icon(
                  onPressed: () => _confirmarSuspension(reporte),
                  icon: const Icon(Icons.block_rounded, size: 15, color: Colors.redAccent),
                  label: const Text('Suspender usuario', style: TextStyle(color: Colors.redAccent)),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
