import 'package:flutter/material.dart';

/// Tipos de filtro para los spots del mapa
enum FiltroSpotTipo {
  reventas,
  puestosDeComida,
  bazares,
}

/// Respuesta devuelta al cerrar el modal de filtros
class FiltroSpotsRespuesta {
  final bool verTodos;
  final FiltroSpotTipo? filtro;

  const FiltroSpotsRespuesta.verTodos() : verTodos = true, filtro = null;
  const FiltroSpotsRespuesta.aplicar(this.filtro) : verTodos = false;
}

/// Modal inferior de filtros ("Filtrar spots")
class FiltrarSpotsBottomSheet extends StatefulWidget {
  final FiltroSpotTipo? filtroActual;

  const FiltrarSpotsBottomSheet({super.key, this.filtroActual});

  /// Abre el modal de filtros con esquinas redondeadas y estilo limpio
  static Future<FiltroSpotsRespuesta?> show(
    BuildContext context, {
    FiltroSpotTipo? filtroActual,
  }) {
    return showModalBottomSheet<FiltroSpotsRespuesta>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FiltrarSpotsBottomSheet(filtroActual: filtroActual),
    );
  }

  @override
  State<FiltrarSpotsBottomSheet> createState() =>
      _FiltrarSpotsBottomSheetState();
}

class _FiltrarSpotsBottomSheetState extends State<FiltrarSpotsBottomSheet> {
  static const Color _primaryOrange = Color(0xFFF05A24);
  static const Color _darkText = Color(0xFF1E1E1E);
  static const Color _mutedText = Color(0xFF6B7280);
  static const Color _unselectedBg = Color(0xFFF4F5F7);
  static const Color _unselectedBorder = Color(0xFFE5E7EB);
  static const Color _unselectedIconBg = Color(0xFFE5E7EB);
  static const Color _unselectedIconColor = Color(0xFF4B5563);
  static const Color _unselectedRadioBorder = Color(0xFFD1D5DB);
  static const Color _selectedBg = Color(0xFFFFF3EE);
  static const Color _selectedBorder = Color(0xFFF05A24);
  static const Color _selectedIconBg = Color(0xFFFFE4D6);

  FiltroSpotTipo? _seleccionado;

  @override
  void initState() {
    super.initState();
    _seleccionado = widget.filtroActual;
  }

  Widget _buildOptionCard({
    required FiltroSpotTipo tipo,
    required String titulo,
    required String subtitulo,
    required IconData icono,
  }) {
    final isSelected = _seleccionado == tipo;

    return GestureDetector(
      onTap: () {
        setState(() {
          _seleccionado = tipo;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? _selectedBg : _unselectedBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? _selectedBorder : _unselectedBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            // Contenedor cuadrado redondeado 44x44
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isSelected ? _selectedIconBg : _unselectedIconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icono,
                color: isSelected ? _primaryOrange : _unselectedIconColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            // Título y subtítulo
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: _darkText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitulo,
                    style: const TextStyle(
                      fontSize: 13,
                      color: _mutedText,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Círculo de selección 24x24
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? _primaryOrange : Colors.transparent,
                border: isSelected
                    ? null
                    : Border.all(
                        color: _unselectedRadioBorder,
                        width: 1.8,
                      ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check,
                      size: 16,
                      color: Colors.white,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Indicador superior (Drag handle)
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Encabezado
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 16, 16),
              child: Row(
                children: [
                  const Text(
                    'Filtrar spots',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: _darkText,
                    ),
                  ),
                  const Spacer(),
                  // Botón de texto "Ver todos"
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(
                        context,
                        const FiltroSpotsRespuesta.verTodos(),
                      );
                    },
                    child: const Text(
                      'Ver todos',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: _primaryOrange,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Botón cerrar "X"
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF4F5F7),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 18,
                        color: _darkText,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 3 Tarjetas de opción
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: [
                  _buildOptionCard(
                    tipo: FiltroSpotTipo.reventas,
                    titulo: 'Reventas',
                    subtitulo: 'Artículos de segunda mano entre usuarios',
                    icono: Icons.inventory_2_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildOptionCard(
                    tipo: FiltroSpotTipo.puestosDeComida,
                    titulo: 'Puestos de comida',
                    subtitulo: 'Locales, antojitos y comida preparada',
                    icono: Icons.restaurant,
                  ),
                  const SizedBox(height: 12),
                  _buildOptionCard(
                    tipo: FiltroSpotTipo.bazares,
                    titulo: 'Bazares',
                    subtitulo: 'Ropa, accesorios y mercados locales',
                    icono: Icons.storefront_outlined,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Botón inferior fijo tipo píldora "Aplicar filtro"
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(
                      context,
                      FiltroSpotsRespuesta.aplicar(_seleccionado),
                    );
                  },
                  child: const Text(
                    'Aplicar filtro',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
