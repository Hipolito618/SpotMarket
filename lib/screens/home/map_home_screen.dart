import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../core/controllers/theme_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../models/spot_item.dart';
import '../../services/connectivity_service.dart';
import '../../services/chat_service.dart';
import '../../services/favorites_service.dart';
import '../../services/pending_queue.dart';
import '../../services/spot_repository.dart';
import '../../services/spot_service.dart';
import '../../widgets/app_bottom_nav_bar.dart';
import '../../widgets/filtrar_spots_bottom_sheet.dart';
import '../../widgets/spot_options_sheet.dart';
import '../../widgets/spot_preview_modal.dart';
import '../chat/chats_list_screen.dart';
import '../spots/add_spot_screen.dart';

class MapHomeScreen extends StatefulWidget {
  const MapHomeScreen({super.key});

  /// Hook para simular la respuesta de OSRM en pruebas automatizadas
  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(String url)? mockOsrmClient;

  /// Hook para simular la posición GPS en pruebas automatizadas
  @visibleForTesting
  static Future<Position?> Function()? mockGetCurrentPosition;

  @override
  State<MapHomeScreen> createState() => _MapHomeScreenState();
}

class _MapHomeScreenState extends State<MapHomeScreen> {
  final MapController _mapController = MapController();
  final DraggableScrollableController _sheetController = DraggableScrollableController();

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _textoBusqueda = '';

  StreamSubscription<Position>? _positionStreamSub;

  // Ubicación por defecto de respaldo en San Luis Potosí centro (Lat: 22.1565, Lng: -100.9855)
  static const LatLng _defaultLocation = LatLng(22.1565, -100.9855);

  LatLng _userLocation = _defaultLocation;
  bool _hasGpsLocation = false;

  FiltroSpotTipo? _filtroActivo;
  SpotItem? _selectedSpot;
  double _currentSheetSize = 0.18;

  // Estado de carga para los spots dinámicos desde Supabase
  bool _isLoadingSpots = true;

  // Indica que la última consulta falló y no había datos guardados para mostrar
  bool _errorCarga = false;

  // Variables para trazado de ruta por calles con OSRM
  List<LatLng> _puntosRuta = [];
  Map<String, dynamic>? _destinoRuta;
  String _infoRuta = '';
  bool _cargandoRuta = false;

  @visibleForTesting
  List<LatLng> get puntosRuta => _puntosRuta;
  @visibleForTesting
  Map<String, dynamic>? get destinoRuta => _destinoRuta;
  @visibleForTesting
  String get infoRuta => _infoRuta;
  @visibleForTesting
  bool get cargandoRuta => _cargandoRuta;
  @visibleForTesting
  Future<void> trazarRutaParaPruebas(dynamic spot) => _trazarRutaHacia(spot);
  Future<void> trazarRutaHacia(dynamic spot) => _trazarRutaHacia(spot);

  // --- PINES DE PRUEBA EN SAN LUIS POTOSÍ (RESPALDO Y REFERENCIA) ---
  static final List<SpotItem> _pinesEjemplo = [
    // A) ZONA CENTRO / EJE VIAL / ALAMEDA (Ubicación exacta de la conexión SLP)
    SpotItem(
      id: 'slp_centro_1',
      title: 'Enchiladas Potosinas y Antojitos La Alameda',
      price: 55.0,
      type: SpotType.localBusiness,
      category: 'Puesto',
      distance: 'a 95 m',
      exactAddress: 'Av. Universidad 180, Col. Alameda / Centro, SLP',
      position: LatLng(22.1525, -100.9715),
      imageUrl: 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=200&q=80',
      description: 'Enchiladas potosinas tradicionales con cecina, frijoles refritos y cueritos.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000001',
    ),
    SpotItem(
      id: 'slp_centro_2',
      title: 'Bazar Urbano Ropa y Calzado Vintage',
      price: 85.0,
      type: SpotType.reseller,
      category: 'Bazar',
      distance: 'a 140 m',
      meetingPoints: ['Kiosco Alameda Central', 'Plaza del Carmen', 'Cineteca Alameda'],
      position: LatLng(22.1508, -100.9732),
      imageUrl: 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=200&q=80',
      description: 'Prendas vintage unisex, sneakers retro y accesorios artesanales.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000002',
    ),
    SpotItem(
      id: 'slp_centro_3',
      title: 'Raspados y Helados Artesanales El Sol',
      price: 35.0,
      type: SpotType.localBusiness,
      category: 'Puesto',
      distance: 'a 210 m',
      exactAddress: 'Calle Manuel José Othón 310, Centro, SLP',
      position: LatLng(22.1532, -100.9730),
      imageUrl: 'https://images.unsplash.com/photo-1501443762994-82bd5dace89a?w=200&q=80',
      description: 'Nieve artesanal de garambullo, guanábana y raspados de rompope con nuez.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000003',
    ),
    SpotItem(
      id: 'slp_centro_4',
      title: 'Chácharas y Bazar Don Pepe',
      price: 110.0,
      type: SpotType.reseller,
      category: 'Segunda mano',
      distance: 'a 280 m',
      meetingPoints: ['Glorieta Bocanegra', 'Estación Ferrocarril', 'OXXO Eje Vial'],
      position: LatLng(22.1498, -100.9712),
      imageUrl: 'https://images.unsplash.com/photo-1588702547923-7093a6c3ba33?w=200&q=80',
      description: 'Relojes antiguos, herramientas para el hogar, juguetes coleccionables y cables.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000004',
    ),

    // B) ZONA COLONIA POPULAR (SLP)
    SpotItem(
      id: 'slp_pop_1',
      title: 'Raspas y Antojitos Doña Lolis',
      price: 35.0,
      type: SpotType.localBusiness,
      category: 'Puesto',
      distance: 'a 1.8 km',
      exactAddress: 'Calle Durango 410, Col. Popular, SLP',
      position: LatLng(22.1645, -100.9620),
      imageUrl: 'https://images.unsplash.com/photo-1501443762994-82bd5dace89a?w=200&q=80',
      description: 'Raspados artesanales de fresa, tamarindo y durazno con leche condensada y chilitos.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000005',
    ),
    SpotItem(
      id: 'slp_pop_2',
      title: 'Bazar de Garage Ropa Vintage',
      price: 90.0,
      type: SpotType.reseller,
      category: 'Bazar',
      distance: 'a 1.9 km',
      meetingPoints: ['OXXO Plaza San Luis', 'Kiosco Central Col. Popular', 'Parque Morales'],
      position: LatLng(22.1630, -100.9605),
      imageUrl: 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=200&q=80',
      description: 'Chamarras noventeras, jeans mom fit y playeras de bandas de rock.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000006',
    ),
    SpotItem(
      id: 'slp_pop_3',
      title: 'Elotes y Esquites El Chino',
      price: 40.0,
      type: SpotType.localBusiness,
      category: 'Puesto',
      distance: 'a 2.1 km',
      exactAddress: 'Av. México esq. Col. Popular, SLP',
      position: LatLng(22.1660, -100.9640),
      imageUrl: 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=200&q=80',
      description: 'Esquites con tuétano, chile del que pica y del que no pica, epazote y mayonesa con limón.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000007',
    ),

    // C) ZONA UNIVERSITARIA UASLP (Niño Artillero / Manuel Nava)
    SpotItem(
      id: 'slp_uaslp_1',
      title: 'Copias, Calculadoras y Chácharas de Inge',
      price: 120.0,
      type: SpotType.reseller,
      category: 'Segunda mano',
      distance: 'a 4.8 km',
      meetingPoints: ['Facultad de Ingeniería UASLP', 'Glorieta González Bocanegra', 'Edificio Central UASLP'],
      position: LatLng(22.1495, -101.0185),
      imageUrl: 'https://images.unsplash.com/photo-1588702547923-7093a6c3ba33?w=200&q=80',
      description: 'Calculadoras científicas, reglas T, batas de laboratorio y adaptadores.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000008',
    ),
    SpotItem(
      id: 'slp_uaslp_2',
      title: 'Tortas y Gorditas El Estudiante',
      price: 45.0,
      type: SpotType.localBusiness,
      category: 'Puesto',
      distance: 'a 4.6 km',
      exactAddress: 'Av. Manuel Nava 205, Zona Universitaria, SLP',
      position: LatLng(22.1480, -101.0160),
      imageUrl: 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=200&q=80',
      description: 'Gorditas de chicharrón prensado, deshebrada y tortas calientes recién hechas.',
      isOpen: true,
      sellerId: '00000000-0000-0000-0000-000000000009',
    ),
    SpotItem(
      id: 'slp_uaslp_3',
      title: 'Remate de Libros y Apuntes',
      price: 70.0,
      type: SpotType.reseller,
      category: 'Bazar',
      distance: 'a 5.0 km',
      meetingPoints: ['Entrada Niño Artillero', 'Cafetería Central UASLP', 'Plaza del Ángel'],
      position: LatLng(22.1510, -101.0200),
      imageUrl: 'https://images.unsplash.com/photo-1539185441755-769473a23570?w=200&q=80',
      description: 'Libros de cálculo, física, medicina, formularios y novelas clásicas.',
      isOpen: false,
      sellerId: '00000000-0000-0000-0000-000000000010',
    ),
  ];

  // Lista activa de spots que alimenta el mapa (inicialmente con respaldo, sobreescrita por Supabase)
  late List<SpotItem> _spots = List.of(_pinesEjemplo);

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(_onSearchFocusChanged);
    FavoritesService.instance.cargar().then((_) {
      if (mounted) setState(() {});
    });
    ConnectivityService.instance.isOnline.addListener(_alCambiarConexion);
    _cargarSpotsDesdeSupabase().then((_) => _sincronizarPendientes());
    _initLocation();
  }

  void _onSearchFocusChanged() {
    if (mounted) setState(() {});
  }

  /// Envía las publicaciones guardadas sin conexión y vuelve a consultar el mapa.
  Future<void> _sincronizarPendientes() async {
    if (PendingQueue.instance.cantidad == 0) return;
    await PendingQueue.instance.sincronizar();
    if (mounted) await _cargarSpotsDesdeSupabase();
  }

  /// Al recuperar la red se sincroniza la cola y se actualiza el catálogo.
  Future<void> _alCambiarConexion() async {
    if (!ConnectivityService.instance.isOnline.value) return;
    await PendingQueue.instance.sincronizar();
    if (mounted) await _cargarSpotsDesdeSupabase();
  }

  /// Carga los spots activos (Supabase o, si falla, la copia guardada en el dispositivo)
  /// y les agrega las publicaciones que aún están pendientes de enviar.
  Future<void> _cargarSpotsDesdeSupabase() async {
    if (!mounted) return;
    setState(() {
      _isLoadingSpots = true;
      _errorCarga = false;
    });

    void mostrarAviso(String mensaje) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(mensaje),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      });
    }

    try {
      final spotsDb = await SpotRepository.obtenerSpotsActivos();
      if (!mounted) return;
      if (spotsDb.isEmpty && !await SpotService.puedeUsarSupabase()) {
        mostrarAviso('Sin conexión con Supabase. Mostrando mapa local.');
      }
      final pendientes = PendingQueue.instance.spotsPendientes;
      final idsPendientes = pendientes.map((s) => s.id).toSet();
      setState(() {
        if (spotsDb.isNotEmpty || pendientes.isNotEmpty) {
          _spots = [
            ...pendientes,
            ...spotsDb.where((s) => !idsPendientes.contains(s.id)),
          ];
        } else if (_spots.isEmpty) {
          _spots = List.of(_pinesEjemplo);
        }
        _isLoadingSpots = false;
      });
    } catch (e) {
      debugPrint('Nota al cargar spots desde Supabase: $e');
      if (!mounted) return;
      final pendientes = PendingQueue.instance.spotsPendientes;
      final idsPendientes = pendientes.map((s) => s.id).toSet();
      setState(() {
        _spots = [
          ...pendientes,
          ..._pinesEjemplo.where((s) => !idsPendientes.contains(s.id)),
        ];
        _isLoadingSpots = false;
        _errorCarga = true;
      });
      mostrarAviso(
        'No se pudo conectar con Supabase. Se muestra el mapa local.',
      );
    }
  }

  @override
  void dispose() {
    ConnectivityService.instance.isOnline.removeListener(_alCambiarConexion);
    _positionStreamSub?.cancel();
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _sheetController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// Inicializa la posición GPS y configura el fallback seguro
  Future<void> _initLocation() async {
    try {
      final Position? position = await _determinePosition();
      if (position != null && mounted) {
        final LatLng userPos = LatLng(position.latitude, position.longitude);
        setState(() {
          _userLocation = userPos;
          _hasGpsLocation = true;
        });
        // Centrado inicial de la cámara al obtener la primera lectura exitosa
        _mapController.move(userPos, 15.5);
        _startPositionStream();
      } else if (mounted) {
        // Fallback de respaldo en San Luis Potosí centro (Lat: 22.1565, Lng: -100.9855) con zoom 14.5
        setState(() {
          _userLocation = _defaultLocation;
          _hasGpsLocation = false;
        });
        _mapController.move(_defaultLocation, 14.5);
      }
    } catch (e) {
      debugPrint('Error en inicialización de ubicación: $e');
      if (mounted) {
        setState(() {
          _userLocation = _defaultLocation;
          _hasGpsLocation = false;
        });
        _mapController.move(_defaultLocation, 14.5);
      }
    }
  }

  /// Función dedicada: Manejo seguro de permisos y servicio GPS
  Future<Position?> _determinePosition() async {
    // 1. Verifica si el servicio de ubicación del dispositivo está activo
    bool serviceEnabled = false;
    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
    } catch (e) {
      debugPrint('Error al verificar servicio de ubicación: $e');
      return null;
    }

    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'El servicio de ubicación GPS está desactivado. Actívalo para ubicarte en el mapa.',
            ),
            action: SnackBarAction(
              label: 'Activar',
              onPressed: () => Geolocator.openLocationSettings(),
            ),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
      return null;
    }

    // 2. Evalúa el estado de permisos
    LocationPermission permission;
    try {
      permission = await Geolocator.checkPermission();
    } catch (e) {
      debugPrint('Error al consultar permisos de ubicación: $e');
      return null;
    }

    if (permission == LocationPermission.denied) {
      try {
        permission = await Geolocator.requestPermission();
      } catch (e) {
        debugPrint('Error al solicitar permiso de ubicación: $e');
        return null;
      }

      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                'Permiso de ubicación denegado. Mostrando vista general en San Luis Potosí.',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        _showPermissionDeniedForeverAlert();
      }
      return null;
    }

    // 3. Con permisos concedidos, obtiene la posición actual con LocationAccuracy.high
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (e) {
      debugPrint('Timeout o fallo obteniendo coordenadas GPS: $e');
      return null;
    }
  }

  /// Alerta explicando que los permisos de ubicación están deshabilitados permanentemente
  void _showPermissionDeniedForeverAlert() {
    showDialog(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF22201D) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFD81B60).withAlpha(30),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.location_off_rounded, color: Color(0xFFD81B60), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Ubicación requerida',
                  style: GoogleFonts.rubik(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Los permisos de ubicación están deshabilitados permanentemente. Para poder mostrarte tu posición exacta y los bazares cercanos en el mapa, habilítalos desde los ajustes de la aplicación.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancelar',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                Geolocator.openAppSettings();
              },
              icon: const Icon(Icons.settings_rounded, size: 18),
              label: Text(
                'Abrir Ajustes',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF05A24),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Suscripción al stream de seguimiento en tiempo real con distanceFilter: 10
  void _startPositionStream() {
    _positionStreamSub?.cancel();
    _positionStreamSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen(
          (Position position) {
        if (!mounted) return;
        setState(() {
          _userLocation = LatLng(position.latitude, position.longitude);
          _hasGpsLocation = true;
        });
      },
      onError: (dynamic error) {
        debugPrint('Error en stream de seguimiento GPS: $error');
      },
    );
  }

  /// Calcula y formatea la distancia exacta en metros o kilómetros respecto a la ubicación del usuario
  String _formatExactDistance(SpotItem spot) {
    if (spot.position == null) return spot.distance;
    final meters = const Distance().as(LengthUnit.Meter, _userLocation, spot.position!);
    if (meters < 1000) {
      return 'a ${meters.round()} m';
    } else {
      return 'a ${(meters / 1000).toStringAsFixed(1)} km';
    }
  }

  /// Lista completa de spots cargados en memoria
  List<SpotItem> get _todosLosSpots => _spots;

  /// Spots visibles resultantes al encadenar el filtro de categoría (_filtroActivo) y búsqueda en vivo (_textoBusqueda)
  List<SpotItem> get _spotsVisibles {
    List<SpotItem> list = List.of(_todosLosSpots);

    // 1. Filtro de categoría (_filtroActivo): si está activo, filtra por Reventas (es_local == false), Puestos de comida o Bazares
    if (_filtroActivo != null) {
      switch (_filtroActivo!) {
        case FiltroSpotTipo.reventas:
          list = list.where((s) {
            final cat = s.category.toLowerCase();
            return !s.isLocalBusiness ||
                s.type == SpotType.reseller ||
                s.categoryId == 3 ||
                cat.contains('reventa') ||
                cat.contains('segunda');
          }).toList();
          break;
        case FiltroSpotTipo.puestosDeComida:
          list = list.where((s) {
            final cat = s.category.toLowerCase();
            final isComida = s.categoryId == 1 ||
                cat.contains('comida') ||
                cat.contains('antojito') ||
                cat.contains('alimento') ||
                cat.contains('local') ||
                (!cat.contains('bazar') && s.categoryId != 2);
            return s.isLocalBusiness && isComida;
          }).toList();
          break;
        case FiltroSpotTipo.bazares:
          list = list.where((s) {
            final cat = s.category.toLowerCase();
            final title = s.title.toLowerCase();
            return s.categoryId == 2 ||
                cat.contains('bazar') ||
                title.contains('bazar');
          }).toList();
          break;
      }
    }

    // 2. Filtro de búsqueda (_textoBusqueda): si _textoBusqueda.isNotEmpty, conserva únicamente los spots
    // donde titulo, descripcion o direccion contengan _textoBusqueda.
    if (_textoBusqueda.isNotEmpty) {
      list = list.where((s) {
        final titulo = (s['titulo'] ?? s.title).toString().toLowerCase();
        final descripcion = (s['descripcion'] ?? s.description ?? '').toString().toLowerCase();
        final direccion = (s['direccion'] ?? s.exactAddress ?? '').toString().toLowerCase();
        final puntosEntrega = (s.meetingPoints?.join(' ') ?? '').toLowerCase();
        return titulo.contains(_textoBusqueda) ||
            descripcion.contains(_textoBusqueda) ||
            direccion.contains(_textoBusqueda) ||
            puntosEntrega.contains(_textoBusqueda);
      }).toList();
    }

    // Ordenar automáticamente por distancia exacta a la ubicación del usuario (más cercanos primero)
    list.sort((a, b) {
      if (a.position == null || b.position == null) return 0;
      final distA = const Distance().as(LengthUnit.Meter, _userLocation, a.position!);
      final distB = const Distance().as(LengthUnit.Meter, _userLocation, b.position!);
      return distA.compareTo(distB);
    });

    return list;
  }

  /// Alias para mantener compatibilidad con referencias previas
  List<SpotItem> get _filteredSpots => _spotsVisibles;

  /// Al tocar un marcador, centra la cámara exactamente en el puesto y abre SpotPreviewModal con distancia exacta
  void _onSpotSelected(SpotItem spot) {
    setState(() => _selectedSpot = spot);
    if (spot.position != null) {
      _mapController.move(spot.position!, 15.5);
    }
    final spotWithExactDist = spot.copyWith(distance: _formatExactDistance(spot));
    SpotPreviewModal.show(
      context,
      spotWithExactDist,
      onDirectionsTap: (s) {
        _trazarRutaHacia({
          'id': s.id,
          'titulo': s.title,
          'title': s.title,
          'latitud': s.position?.latitude,
          'longitud': s.position?.longitude,
          'lat': s.position?.latitude,
          'lng': s.position?.longitude,
          'exactAddress': s.exactAddress,
        });
      },
    );
  }

  /// Agrega o quita un puesto de favoritos y confirma la acción al usuario
  Future<void> _alternarFavorito(SpotItem spot) async {
    final agregado = await FavoritesService.instance.alternar(spot.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(agregado ? 'Agregado a favoritos' : 'Quitado de favoritos'),
        duration: const Duration(milliseconds: 1500),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  /// Menú de opciones del puesto (mantener presionado)
  void _mostrarOpciones(SpotItem spot) {
    SpotOptionsSheet.show(
      context,
      spot: spot,
      esFavorito: FavoritesService.instance.esFavorito(spot.id),
      onVerDetalle: () => _onSpotSelected(spot),
      onAlternarFavorito: () => _alternarFavorito(spot),
      onVerEnMapa: () => _centrarEnSpot(spot),
      onComoLlegar: () => _trazarRutaHacia({
        'id': spot.id,
        'titulo': spot.title,
        'title': spot.title,
        'latitud': spot.position?.latitude,
        'longitud': spot.position?.longitude,
        'lat': spot.position?.latitude,
        'lng': spot.position?.longitude,
        'exactAddress': spot.exactAddress,
      }),
    );
  }

  /// Traza la ruta por calles desde la ubicación actual del usuario hasta el puesto o spot seleccionado
  Future<void> _trazarRutaHacia(dynamic spot) async {
    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Calculando ruta...'),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }

    double? spotLat;
    double? spotLng;
    Map<String, dynamic> destinoMap;

    if (spot is SpotItem) {
      spotLat = spot.position?.latitude;
      spotLng = spot.position?.longitude;
      destinoMap = {
        'id': spot.id,
        'titulo': spot.title,
        'title': spot.title,
        'latitud': spotLat,
        'longitud': spotLng,
        'lat': spotLat,
        'lng': spotLng,
        'exactAddress': spot.exactAddress,
      };
    } else if (spot is Map) {
      destinoMap = Map<String, dynamic>.from(spot);
      final rawLat = spot['latitud'] ??
          spot['lat'] ??
          spot['latitude'] ??
          (spot['position'] as LatLng?)?.latitude;
      final rawLng = spot['longitud'] ??
          spot['lng'] ??
          spot['longitude'] ??
          (spot['position'] as LatLng?)?.longitude;
      spotLat = rawLat is num ? rawLat.toDouble() : double.tryParse(rawLat?.toString() ?? '');
      spotLng = rawLng is num ? rawLng.toDouble() : double.tryParse(rawLng?.toString() ?? '');
    } else {
      return;
    }

    if (spotLat == null || spotLng == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Este spot no cuenta con coordenadas válidas.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final LatLng destino = LatLng(spotLat, spotLng);

    setState(() {
      _cargandoRuta = true;
      _destinoRuta = destinoMap;
    });

    // 1. Obtener punto de origen válido (garantiza que nunca sea null, evitando bloqueo en emulador)
    LatLng origen = _userLocation;

    if (_hasGpsLocation) {
      // 1. Si ya tienes una ubicación del usuario en estado, úsala.
      origen = _userLocation;
    } else if (MapHomeScreen.mockGetCurrentPosition != null) {
      try {
        final mockPos = await MapHomeScreen.mockGetCurrentPosition!();
        if (mockPos != null) {
          origen = LatLng(mockPos.latitude, mockPos.longitude);
        }
      } catch (_) {}
    } else {
      // 2. Si no, intenta Geolocator.getCurrentPosition(timeLimit: const Duration(seconds: 3)) dentro de un try/catch.
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            timeLimit: Duration(seconds: 3),
          ),
        ).timeout(const Duration(seconds: 3));
        origen = LatLng(pos.latitude, pos.longitude);
        if (mounted) {
          setState(() {
            _userLocation = origen;
            _hasGpsLocation = true;
          });
        }
      } catch (e) {
        debugPrint('GPS no disponible o tardó más de 3 segundos en emulador: $e');
        // 3. Si el GPS falla o tarda más de 3 segundos (muy común en emuladores), usa _mapController.camera.center
        try {
          origen = _mapController.camera.center;
        } catch (_) {
          origen = _userLocation;
        }
      }
    }

    // 2. Consulta la API pública y gratuita de OSRM usando HttpClient de dart:io con User-Agent
    final uri = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/${origen.longitude},${origen.latitude};${destino.longitude},${destino.latitude}?overview=full&geometries=geojson',
    );

    bool exitoOsrm = false;
    List<LatLng> puntos = [];
    String infoCalculada = '';

    if (MapHomeScreen.mockOsrmClient != null) {
      try {
        final mockData = await MapHomeScreen.mockOsrmClient!(uri.toString());
        if (mockData != null) {
          final routes = mockData['routes'] as List<dynamic>?;
          if (routes != null && routes.isNotEmpty) {
            final firstRoute = routes[0] as Map<String, dynamic>;
            final geometry = firstRoute['geometry'] as Map<String, dynamic>?;
            final coordinates = geometry?['coordinates'] as List<dynamic>?;
            if (coordinates != null && coordinates.isNotEmpty) {
              for (final coord in coordinates) {
                if (coord is List && coord.length >= 2) {
                  final cLng = (coord[0] as num).toDouble();
                  final cLat = (coord[1] as num).toDouble();
                  puntos.add(LatLng(cLat, cLng));
                }
              }
              final dist = (firstRoute['distance'] as num?)?.toDouble() ??
                  Geolocator.distanceBetween(origen.latitude, origen.longitude, destino.latitude, destino.longitude);
              final durSeconds = (firstRoute['duration'] as num?)?.toDouble() ?? (dist / 1.3);
              final min = (durSeconds / 60).round();
              final distStr = dist >= 1000
                  ? '${(dist / 1000).toStringAsFixed(1)} km'
                  : '${dist.round()} m';
              final timeStr = min <= 1 ? '1 min' : '$min min';
              infoCalculada = '$distStr · $timeStr';
              exitoOsrm = true;
            }
          }
        }
      } catch (e) {
        debugPrint('Error en mockOsrmClient: $e');
      }
    } else {
      HttpClient? client;
      try {
        client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
        final request = await client.getUrl(uri).timeout(const Duration(seconds: 5));
        request.headers.set('User-Agent', 'SpotMarketFlutterApp/1.0');
        final response = await request.close().timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) {
          final responseBody = await response.transform(utf8.decoder).join();
          final data = jsonDecode(responseBody) as Map<String, dynamic>;
          final routes = data['routes'] as List<dynamic>?;
          if (routes != null && routes.isNotEmpty) {
            final firstRoute = routes[0] as Map<String, dynamic>;
            final geometry = firstRoute['geometry'] as Map<String, dynamic>?;
            final coordinates = geometry?['coordinates'] as List<dynamic>?;
            if (coordinates != null && coordinates.isNotEmpty) {
              for (final coord in coordinates) {
                if (coord is List && coord.length >= 2) {
                  final cLng = (coord[0] as num).toDouble();
                  final cLat = (coord[1] as num).toDouble();
                  puntos.add(LatLng(cLat, cLng));
                }
              }
              final dist = (firstRoute['distance'] as num?)?.toDouble() ??
                  Geolocator.distanceBetween(origen.latitude, origen.longitude, destino.latitude, destino.longitude);
              final durSeconds = (firstRoute['duration'] as num?)?.toDouble() ?? (dist / 1.3);
              final min = (durSeconds / 60).round();
              final distStr = dist >= 1000
                  ? '${(dist / 1000).toStringAsFixed(1)} km'
                  : '${dist.round()} m';
              final timeStr = min <= 1 ? '1 min' : '$min min';
              infoCalculada = '$distStr · $timeStr';
              exitoOsrm = true;
            }
          }
        }
      } catch (e) {
        debugPrint('Nota al consultar OSRM (se activa respaldo offline): $e');
      } finally {
        client?.close();
      }
    }

    // 4. Respaldo sin internet / error: Si no hay conexión o falla la petición,
    // asigna _puntosRuta = [origen, destino] (línea directa) y calcula
    // la distancia aproximada con Geolocator.distanceBetween(...) indicando "(modo offline)".
    if (!exitoOsrm) {
      final distMeters = Geolocator.distanceBetween(
        origen.latitude,
        origen.longitude,
        destino.latitude,
        destino.longitude,
      );
      final min = (distMeters / 80).round();
      final distStr = distMeters >= 1000
          ? '${(distMeters / 1000).toStringAsFixed(1)} km'
          : '${distMeters.round()} m';
      final timeStr = min <= 1 ? '1 min' : '$min min';

      puntos = [origen, destino];
      infoCalculada = '$distStr · $timeStr (modo offline)';
    }

    if (!mounted) return;

    setState(() {
      _puntosRuta = puntos;
      _infoRuta = infoCalculada;
      _cargandoRuta = false;
    });

    // 5. Centra la cámara del mapa en el punto medio entre origen y destino
    _mapController.move(
      LatLng((origen.latitude + destino.latitude) / 2, (origen.longitude + destino.longitude) / 2),
      15.0,
    );

    try {
      if (_sheetController.isAttached) {
        _sheetController.animateTo(
          0.10,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    } catch (_) {}
  }

  /// Limpia la ruta activa trazada en el mapa
  void _limpiarRuta() {
    setState(() {
      _puntosRuta = [];
      _destinoRuta = null;
      _infoRuta = '';
      _cargandoRuta = false;
    });
  }

  /// Centra el mapa en el puesto y repliega la hoja inferior para dejarlo visible
  void _centrarEnSpot(SpotItem spot) {
    if (spot.position == null) return;
    setState(() => _selectedSpot = spot);
    _mapController.move(spot.position!, 16.5);
    if (_sheetController.isAttached) {
      _sheetController.animateTo(
        0.18,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  /// Recentra la cámara instantáneamente hacia la última coordenada conocida del usuario
  Future<void> _recenterToUser() async {
    try {
      if (_hasGpsLocation) {
        _mapController.move(_userLocation, 15.5);
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Centrado en tu ubicación GPS (${_userLocation.latitude.toStringAsFixed(4)}, ${_userLocation.longitude.toStringAsFixed(4)})',
              ),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      } else {
        // Si aún no se cuenta con GPS, intentar determinar la posición
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Buscando señal GPS en tiempo real...'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
        final Position? pos = await _determinePosition();
        if (pos != null && mounted) {
          final LatLng newPos = LatLng(pos.latitude, pos.longitude);
          setState(() {
            _userLocation = newPos;
            _hasGpsLocation = true;
          });
          _mapController.move(newPos, 15.5);
          _startPositionStream();
        } else if (mounted) {
          _mapController.move(_userLocation, 14.5);
        }
      }
    } catch (e) {
      debugPrint('Error al recentrar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final primaryColor = isDark ? AppColors.darkPrimary : AppColors.lightPrimary;
    final secondaryColor = isDark ? AppColors.darkSecondary : AppColors.lightSecondary;
    final surfaceColor = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final textPrimary = isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    // Servidor OpenStreetMap oficial (100% libre, sin marcas de agua ni API key)
    const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

    return Scaffold(
      body: Stack(
        children: [
          // 1. LIENZO DEL MAPA A PANTALLA COMPLETA
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _defaultLocation,
              initialZoom: 14.5,
              onTap: (tapPosition, point) {
                if (_selectedSpot != null) {
                  setState(() => _selectedSpot = null);
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: tileUrl,
                userAgentPackageName: 'com.spotmarket.app',
                maxZoom: 19,
                tileBuilder: isDark
                    ? (context, tileWidget, tile) {
                  return ColorFiltered(
                    colorFilter: const ColorFilter.matrix(<double>[
                      -0.80, 0, 0, 0, 240, // Red cálido invertido
                      0, -0.80, 0, 0, 235, // Green suave
                      0, 0, -0.80, 0, 225, // Blue reducido para tono carbón cálido
                      0, 0, 0, 1, 0,       // Alpha intacto
                    ]),
                    child: tileWidget,
                  );
                }
                    : null,
              ),
              if (_puntosRuta.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _puntosRuta,
                      color: const Color(0xFFF05A24),
                      strokeWidth: 5.0,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  // Marcador GPS del usuario en tiempo real (Punto azul con halo de precisión animado)
                  Marker(
                    point: _userLocation,
                    width: 48,
                    height: 48,
                    child: const _UserGpsMarker(),
                  ),

                  // Marcadores de puestos hiperlocales en San Luis Potosí
                  ..._spotsVisibles.where((s) => s.position != null).map((spot) {
                    final isBazar = spot.type == SpotType.reseller || spot.category.toLowerCase().contains('bazar');
                    final pinColor = isBazar ? secondaryColor : primaryColor;
                    final isSelected = _selectedSpot?.id == spot.id || _destinoRuta?['id']?.toString() == spot.id;

                    return Marker(
                      point: spot.position!,
                      width: isSelected ? 52 : 44,
                      height: isSelected ? 62 : 54,
                      alignment: Alignment.topCenter,
                      child: _SpotTeardropMarker(
                        pinColor: pinColor,
                        category: spot.displayCategory,
                        title: spot.title,
                        isSelected: isSelected,
                        onTap: () => _onSpotSelected(spot),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),

          // 2. CAPA SUPERIOR FLOTANTE (Barra de búsqueda + Chips horizontales)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Barra de búsqueda cápsula flotante
                  Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(
                        color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(isDark ? 50 : 16),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search_rounded,
                          color: textSecondary,
                          size: 22,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onChanged: (valor) {
                              setState(() => _textoBusqueda = valor.trim().toLowerCase());
                            },
                            style: GoogleFonts.plusJakartaSans(
                              color: textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w500,
                            ),
                            decoration: InputDecoration(
                              hintText: '¿Qué buscas en tu colonia?',
                              hintStyle: GoogleFonts.plusJakartaSans(
                                color: textSecondary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                              suffixIcon: _textoBusqueda.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.close, size: 18, color: textSecondary),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                      splashRadius: 16,
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _textoBusqueda = '');
                                        _searchFocusNode.unfocus();
                                      },
                                    )
                                  : null,
                              suffixIconConstraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(
                                Icons.tune_rounded,
                                color: _filtroActivo != null
                                    ? primaryColor
                                    : textSecondary,
                                size: 20,
                              ),
                              if (_filtroActivo != null)
                                Positioned(
                                  right: -2,
                                  top: -2,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: primaryColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          tooltip: 'Filtrar spots',
                          onPressed: () async {
                            final respuesta =
                                await FiltrarSpotsBottomSheet.show(
                              context,
                              filtroActual: _filtroActivo,
                            );
                            if (!mounted || respuesta == null) return;

                            if (respuesta.verTodos) {
                              setState(() {
                                _filtroActivo = null;
                              });
                              await _cargarSpotsDesdeSupabase();
                            } else {
                              setState(() {
                                _filtroActivo = respuesta.filtro;
                              });
                            }
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                        const SizedBox(width: 8),
                        // Botón de acceso general a la Bandeja de Chats (Inbox)
                        IconButton(
                          icon: Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const ChatsListScreen()),
                            ).then((_) => ChatService.recargarContador());
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.2, end: 0),

                  // Lista flotante de resultados debajo de la barra de búsqueda
                  if (_textoBusqueda.isNotEmpty && _searchFocusNode.hasFocus) ...[
                    const SizedBox(height: 8),
                    Material(
                      elevation: 6,
                      color: surfaceColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
                          width: 1,
                        ),
                      ),
                      shadowColor: Colors.black.withAlpha(isDark ? 80 : 30),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: _spotsVisibles.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                                child: Row(
                                  children: [
                                    Icon(Icons.search_off_rounded, color: textSecondary, size: 22),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        "No se encontraron resultados para '$_textoBusqueda'",
                                        style: GoogleFonts.plusJakartaSans(
                                          fontSize: 14,
                                          color: textSecondary,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                shrinkWrap: true,
                                itemCount: _spotsVisibles.take(5).length,
                                separatorBuilder: (context, index) => Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
                                ),
                                itemBuilder: (context, index) {
                                  final spot = _spotsVisibles[index];
                                  return ListTile(
                                    dense: true,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                                    leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: SizedBox(
                                        width: 40,
                                        height: 40,
                                        child: (spot.imageUrl != null && spot.imageUrl!.isNotEmpty)
                                            ? Image.network(
                                                spot.imageUrl!,
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error, stackTrace) => _buildItemFallbackIcon(spot, isDark),
                                              )
                                            : _buildItemFallbackIcon(spot, isDark),
                                      ),
                                    ),
                                    title: Text(
                                      spot.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.rubik(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: textPrimary,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${spot.isLocalBusiness ? "Puesto" : "Reventa"}${spot.price > 0 ? " • ${spot.formattedPrice}" : ""}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: textSecondary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    onTap: () {
                                      _searchFocusNode.unfocus();
                                      final lat = double.tryParse(spot['latitud']?.toString() ?? '') ?? spot.position?.latitude;
                                      final lng = double.tryParse(spot['longitud']?.toString() ?? '') ?? spot.position?.longitude;
                                      if (lat != null && lng != null) {
                                        _mapController.move(LatLng(lat, lng), 16.5);
                                      }
                                      _onSpotSelected(spot);
                                    },
                                  );
                                },
                              ),
                      ),
                    ).animate().fadeIn(duration: 200.ms).slideY(begin: -0.05, end: 0),
                  ],

                  // Banner flotante de información de Ruta activa trazada
                  if (_puntosRuta.isNotEmpty || _cargandoRuta) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFFF05A24).withAlpha(120),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 80 : 25),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF05A24).withAlpha(isDark ? 40 : 25),
                              shape: BoxShape.circle,
                            ),
                            child: _cargandoRuta
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFF05A24)),
                                    ),
                                  )
                                : const Icon(
                                    Icons.directions_walk_rounded,
                                    color: Color(0xFFF05A24),
                                    size: 20,
                                  ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _destinoRuta?['titulo'] ?? _destinoRuta?['title'] ?? 'Ruta trazada',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.rubik(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                    color: textPrimary,
                                  ),
                                ),
                                Text(
                                  _cargandoRuta ? 'Calculando ruta por calles...' : _infoRuta,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _infoRuta.contains('offline')
                                        ? Colors.orange
                                        : const Color(0xFFF05A24),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close_rounded, size: 20, color: textSecondary),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            splashRadius: 16,
                            tooltip: 'Quitar ruta',
                            onPressed: _limpiarRuta,
                          ),
                        ],
                      ),
                    ).animate().fadeIn(duration: 250.ms).slideY(begin: -0.1, end: 0),
                  ],
                ],
              ),
            ),
          ),

          // Estado de la carga de spots: actualizando, datos guardados o error con reintento
          if (_isLoadingSpots || _errorCarga || SpotRepository.ultimaCargaDesdeCache)
            Positioned(
              top: MediaQuery.of(context).padding.top + 64,
              left: 0,
              right: 0,
              child: Center(
                child: _buildEstadoCarga(
                  isDark: isDark,
                  surfaceColor: surfaceColor,
                  primaryColor: primaryColor,
                  textPrimary: textPrimary,
                ),
              ),
            ),

          // 3. CONTROLES FLOTANTES LATERALES (Ubicación GPS, Modo Claro/Oscuro y + Vender)
          // Se elevan dinámicamente por encima de la hoja deslizable para evitar solapamientos y corregir el bug visual
          AnimatedPositioned(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            right: 16,
            bottom: () {
              final screenHeight = MediaQuery.of(context).size.height;
              final sheetHeight = screenHeight * _currentSheetSize;
              // Si la hoja se expande a pantalla casi completa (> 70%), se ocultan sutilmente para lectura limpia
              if (_currentSheetSize > 0.70) return -120.0;
              // En estado replegado o intermedio, se mantienen flotando bien visibles sobre la hoja
              return (sheetHeight + 20.0).clamp(220.0, (screenHeight - 260.0).clamp(220.0, double.infinity));
            }(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Botón circular para centrar GPS en tiempo real
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _recenterToUser,
                    borderRadius: BorderRadius.circular(25),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(isDark ? 60 : 20),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                        border: Border.all(
                          color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        Icons.my_location_rounded,
                        color: _hasGpsLocation ? const Color(0xFF1E88E5) : textPrimary,
                        size: 22,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Botón circular para alternar Modo Claro / Modo Oscuro
                _buildFloatingThemeButton(isDark, surfaceColor),

                const SizedBox(height: 16),

                // Botón principal flotante "+ Vender"
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () async {
                      final result = await Navigator.push<dynamic>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AddSpotScreen(initialLocation: _userLocation),
                        ),
                      );

                      if (!mounted || result == null) return;

                      if (result is SpotItem) {
                        setState(() {
                          _spots.removeWhere((s) => s.id == result.id);
                          _spots.insert(0, result);
                          _selectedSpot = result;
                        });

                        if (result.position != null) {
                          _mapController.move(result.position!, 16.5);
                        }
                      }

                      // Refresca la lista dinámica de spots desde Supabase
                      await _cargarSpotsDesdeSupabase();
                    },
                    borderRadius: BorderRadius.circular(30),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: primaryColor,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: primaryColor.withAlpha(isDark ? 90 : 120),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_rounded, color: Colors.white, size: 22),
                          const SizedBox(width: 6),
                          Text(
                            'Vender',
                            style: GoogleFonts.plusJakartaSans(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 4. HOJA DESLIZABLE INFERIOR (DraggableScrollableSheet)
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (notification) {
              setState(() {
                _currentSheetSize = notification.extent;
              });
              return true;
            },
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.18,
              minChildSize: 0.18,
              maxChildSize: 0.80,
              snap: true,
              snapSizes: const [0.18, 0.45, 0.80],
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                    border: isDark
                        ? const Border(top: BorderSide(color: Color(0xFF38342F), width: 1))
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(isDark ? 90 : 25),
                        blurRadius: 18,
                        offset: const Offset(0, -4),
                      ),
                    ],
                  ),
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      // 'Drag handle' central
                      Center(
                        child: Container(
                          width: 40,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF4A4640) : const Color(0xFFD6D1C7),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      // Encabezado "Cerca de ti"
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Cerca de ti',
                            style: GoogleFonts.rubik(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          Text(
                            '${_filteredSpots.length} puestos en SLP',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              color: textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      // Lista horizontal visible en estado replegado (18%)
                      SizedBox(
                        height: 78,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _filteredSpots.length,
                          separatorBuilder: (context, index) => const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final spot = _filteredSpots[index];
                            final isSelected = _selectedSpot?.id == spot.id;

                            return _buildSpotHorizontalCard(
                              spot: spot,
                              isSelected: isSelected,
                              isDark: isDark,
                              surfaceColor: surfaceColor,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              primaryColor: primaryColor,
                              onTap: () => _onSpotSelected(spot),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Lista vertical extendida al deslizar hacia arriba
                      Text(
                        'Puestos en San Luis Potosí (Col. Popular y Zona U)',
                        style: GoogleFonts.rubik(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),

                      const SizedBox(height: 12),

                      ..._filteredSpots.map((spot) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12.0),
                          child: _buildSpotVerticalCard(
                            spot: spot,
                            isDark: isDark,
                            surfaceColor: surfaceColor,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            primaryColor: primaryColor,
                            onTap: () => _onSpotSelected(spot),
                          ),
                        );
                      }),

                      const SizedBox(height: 30),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomNavBar(
        currentIndex: 0,
        onSpotAdded: (result) async {
          if (result is SpotItem) {
            setState(() {
              _spots.removeWhere((s) => s.id == result.id);
              _spots.insert(0, result);
              _selectedSpot = result;
            });

            if (result.position != null) {
              _mapController.move(result.position!, 16.5);
            }
          }
          await _cargarSpotsDesdeSupabase();
        },
      ),
    );
  }

  /// Indicador del estado de la carga: actualizando, datos guardados o error con reintento
  Widget _buildEstadoCarga({
    required bool isDark,
    required Color surfaceColor,
    required Color primaryColor,
    required Color textPrimary,
  }) {
    final String mensaje;
    final Widget icono;

    if (_isLoadingSpots) {
      mensaje = 'Actualizando spots...';
      icono = SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(primaryColor),
        ),
      );
    } else if (_errorCarga) {
      mensaje = 'No se pudieron cargar los spots.';
      icono = const Icon(Icons.cloud_off_rounded, size: 14, color: Colors.redAccent);
    } else {
      mensaje = 'Mostrando datos guardados';
      icono = Icon(Icons.history_rounded, size: 14, color: primaryColor);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: surfaceColor.withAlpha(235),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(25),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icono,
          const SizedBox(width: 8),
          Text(
            mensaje,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: textPrimary,
            ),
          ),
          if (_errorCarga && !_isLoadingSpots) ...[
            const SizedBox(width: 10),
            InkWell(
              onTap: _cargarSpotsDesdeSupabase,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(
                  'Reintentar',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: primaryColor,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Botón flotante para alternar tema
  Widget _buildFloatingThemeButton(bool isDark, Color surfaceColor) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => ThemeController.instance.toggleTheme(),
        borderRadius: BorderRadius.circular(25),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF22201D) : Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              if (isDark)
                BoxShadow(
                  color: const Color(0xFFFFB300).withAlpha(60),
                  blurRadius: 14,
                  spreadRadius: 2,
                )
              else
                BoxShadow(
                  color: Colors.black.withAlpha(20),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
            ],
            border: Border.all(
              color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
              width: 1,
            ),
          ),
          child: Center(
            child: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 22,
              color: isDark ? const Color(0xFFFFB300) : const Color(0xFF1E293B),
            )
                .animate(key: ValueKey<bool>(isDark))
                .scale(duration: 250.ms, curve: Curves.easeOutBack)
                .rotate(duration: 350.ms, curve: Curves.easeOut),
          ),
        ),
      ),
    );
  }

  /// Tarjeta horizontal compacta para el DraggableScrollableSheet
  Widget _buildSpotHorizontalCard({
    required SpotItem spot,
    required bool isSelected,
    required bool isDark,
    required Color surfaceColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color primaryColor,
    required VoidCallback onTap,
  }) {
    final cardBg = isDark ? const Color(0xFF2D2A26) : const Color(0xFFF7F5F0);

    return InkWell(
      onTap: onTap,
      onDoubleTap: () => _alternarFavorito(spot),
      onLongPress: () => _mostrarOpciones(spot),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 250,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? primaryColor
                : (isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC)),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            // Miniatura con bordes redondeados
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 58,
                height: 58,
                child: spot.imageUrl != null && spot.imageUrl!.isNotEmpty
                    ? Image.network(
                  spot.imageUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => _buildItemFallbackIcon(spot, isDark),
                )
                    : _buildItemFallbackIcon(spot, isDark),
              ),
            ),
            const SizedBox(width: 10),
            // Detalles del puesto
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    spot.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.rubik(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Text(
                        spot.type == SpotType.localBusiness ? '🏪' : '👗',
                        style: const TextStyle(fontSize: 11),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${spot.displayCategory} • ${_formatExactDistance(spot)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    spot.formattedPrice,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
            if (FavoritesService.instance.esFavorito(spot.id))
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.favorite_rounded, size: 18, color: Color(0xFFD81B60)),
              ),
          ],
        ),
      ),
    );
  }

  /// Tarjeta vertical para vista expandida
  Widget _buildSpotVerticalCard({
    required SpotItem spot,
    required bool isDark,
    required Color surfaceColor,
    required Color textPrimary,
    required Color textSecondary,
    required Color primaryColor,
    required VoidCallback onTap,
  }) {
    final cardBg = isDark ? const Color(0xFF2D2A26) : const Color(0xFFF7F5F0);

    return InkWell(
      onTap: onTap,
      onDoubleTap: () => _alternarFavorito(spot),
      onLongPress: () => _mostrarOpciones(spot),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF38342F) : const Color(0xFFEBE6DC),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 64,
                height: 64,
                child: spot.imageUrl != null && spot.imageUrl!.isNotEmpty
                    ? Image.network(
                  spot.imageUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => _buildItemFallbackIcon(spot, isDark),
                )
                    : _buildItemFallbackIcon(spot, isDark),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          spot.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.rubik(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: spot.isOpen
                              ? Colors.green.withAlpha(25)
                              : Colors.red.withAlpha(25),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          spot.isOpen ? 'Abierto' : 'Cerrado',
                          style: TextStyle(
                            color: spot.isOpen ? Colors.green : Colors.red,
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${spot.displayCategory} • ${_formatExactDistance(spot)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    spot.formattedPrice,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
            if (FavoritesService.instance.esFavorito(spot.id))
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.favorite_rounded, size: 20, color: Color(0xFFD81B60)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemFallbackIcon(SpotItem spot, bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF3A3631) : const Color(0xFFE5E0D8),
      child: Center(
        child: Text(
          spot.displayCategory.toLowerCase().contains('bazar') || spot.type == SpotType.reseller
              ? '👗'
              : (spot.title.toLowerCase().contains('elote') ? '🌽' : '🏪'),
          style: const TextStyle(fontSize: 24),
        ),
      ),
    );
  }
}

/// Marcador estilizado en forma de gota invertida (Teardrop Pin)
class _SpotTeardropMarker extends StatelessWidget {
  final Color pinColor;
  final String category;
  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  const _SpotTeardropMarker({
    required this.pinColor,
    required this.category,
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final double width = isSelected ? 48 : 42;
    final double height = isSelected ? 58 : 52;
    final double innerCircle = isSelected ? 26 : 22;

    Widget iconContent;
    final lowerTitle = title.toLowerCase();
    final lowerCategory = category.toLowerCase();

    if (lowerCategory.contains('bazar') || lowerCategory.contains('segunda') || lowerCategory.contains('reventa')) {
      iconContent = Image.asset(
        'assets/images/logo.png',
        width: isSelected ? 18 : 15,
        height: isSelected ? 18 : 15,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Icon(
          Icons.storefront_outlined,
          size: isSelected ? 16 : 13,
          color: pinColor,
        ),
      );
    } else if (lowerTitle.contains('elote') || lowerTitle.contains('esquite')) {
      iconContent = Text(
        '🌽',
        style: TextStyle(fontSize: isSelected ? 14 : 12),
      );
    } else if (lowerTitle.contains('torta') || lowerTitle.contains('gordita') || lowerTitle.contains('taco') || lowerCategory.contains('comida')) {
      iconContent = Text(
        '🌮',
        style: TextStyle(fontSize: isSelected ? 14 : 12),
      );
    } else {
      iconContent = Icon(
        Icons.storefront_rounded,
        size: isSelected ? 16 : 13,
        color: pinColor,
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: width,
        height: height,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            CustomPaint(
              size: Size(width, height),
              painter: _TeardropPinPainter(color: pinColor),
            ),
            Positioned(
              top: isSelected ? 5.5 : 4.5,
              child: Container(
                width: innerCircle,
                height: innerCircle,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Center(child: iconContent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// CustomPainter para dibujar la silueta suave de la gota/pin
class _TeardropPinPainter extends CustomPainter {
  final Color color;

  const _TeardropPinPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final r = w / 2;

    final path = Path();
    path.moveTo(w / 2, h);
    path.cubicTo(w * 0.12, h * 0.65, 0, r * 1.35, 0, r);
    path.arcTo(
      Rect.fromLTWH(0, 0, w, w),
      3.14159265,
      3.14159265,
      false,
    );
    path.cubicTo(w, r * 1.35, w * 0.88, h * 0.65, w / 2, h);
    path.close();

    // Sombra del marcador
    canvas.drawShadow(path, Colors.black.withAlpha(70), 4, true);

    // Cuerpo del marcador
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _TeardropPinPainter oldDelegate) => oldDelegate.color != color;
}

/// Marcador GPS animado con halo de precisión suave y gestión limpia de AnimationController
class _UserGpsMarker extends StatefulWidget {
  const _UserGpsMarker();

  @override
  State<_UserGpsMarker> createState() => _UserGpsMarkerState();
}

class _UserGpsMarkerState extends State<_UserGpsMarker> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Halo de precisión translúcido
          ScaleTransition(
            scale: _scaleAnimation,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF2196F3).withAlpha(45),
              ),
            ),
          ),
          // Punto GPS central con aro blanco nítido
          Container(
            width: 17,
            height: 17,
            decoration: BoxDecoration(
              color: const Color(0xFF1E88E5),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.8),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1E88E5).withAlpha(140),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}