import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'connectivity_service.dart';
import 'local_cache.dart';
import 'spot_repository.dart';
import 'spot_service.dart';

/// Modelo con los datos del perfil de usuario en spotMarket
class UserProfileData {
  final String id;
  final String nombre;
  final String correo;
  final String? fotoPerfil;
  final String rolNombre;
  final double reputacion;
  final DateTime fechaRegistro;

  const UserProfileData({
    required this.id,
    required this.nombre,
    required this.correo,
    this.fotoPerfil,
    required this.rolNombre,
    required this.reputacion,
    required this.fechaRegistro,
  });

  /// Rol 3: Administrador
  bool get esAdmin => rolNombre.toLowerCase().contains('admin');

  /// Rol 2: Vendedor / Local
  bool get esVendedor =>
      rolNombre.toLowerCase().contains('vendedor') ||
      rolNombre.toLowerCase().contains('local') ||
      rolNombre.toLowerCase().contains('comercio') ||
      rolNombre.toLowerCase().contains('negocio');

  /// Rol 1: Vecino (Comprador estándar)
  bool get esVecino => !esAdmin && !esVendedor;

  factory UserProfileData.fromMap(Map<String, dynamic> map, {String? defaultEmail}) {
    // 1. Extraer nombre de rol desde la relación 'rol(*)' o 'Rol(*)'
    String rol = 'Vecino';
    final rolData = map['rol'] ?? map['Rol'];
    if (rolData is Map) {
      final nombreRol = rolData['nombre_rol'] ?? rolData['Nombre_rol'] ?? rolData['nombre'];
      if (nombreRol != null) rol = nombreRol.toString();
    } else if (map['nombre_rol'] != null || map['Nombre_rol'] != null) {
      rol = (map['nombre_rol'] ?? map['Nombre_rol']).toString();
    }

    // 2. Extraer reputación numérica
    double rep = 5.0;
    final repVal = map['reputacion'] ?? map['Reputacion'];
    if (repVal != null) {
      rep = double.tryParse(repVal.toString()) ?? 5.0;
    }

    // 3. Extraer fecha de registro
    DateTime fecha = DateTime.now();
    final fechaVal = map['fecha_registro'] ?? map['Fecha_registro'];
    if (fechaVal != null) {
      fecha = DateTime.tryParse(fechaVal.toString()) ?? DateTime.now();
    }

    return UserProfileData(
      id: (map['clave_usuario'] ?? map['Clave_usuario'] ?? map['id'] ?? '').toString(),
      nombre: (map['nombre_usuario'] ?? map['Nombre_usuario'] ?? map['nombre'] ?? 'Usuario').toString(),
      correo: (map['correo_electronico'] ?? map['Correo_electronico'] ?? defaultEmail ?? 'usuario@spotmarket.com').toString(),
      fotoPerfil: (map['foto_perfil'] ?? map['Foto_perfil'])?.toString(),
      rolNombre: rol,
      reputacion: rep,
      fechaRegistro: fecha,
    );
  }
}

/// Contenedor completo con el perfil de usuario y sus spots propios
class UserFullProfile {
  final UserProfileData perfil;
  final List<Map<String, dynamic>> spots;

  const UserFullProfile({
    required this.perfil,
    required this.spots,
  });
}

/// Servicio encargado de la consulta y sincronización de datos de perfil y publicaciones en Supabase
class UserService {
  /// Acceso al cliente global de Supabase
  static SupabaseClient get client => Supabase.instance.client;

  /// Hook para pruebas unitarias de perfil
  @visibleForTesting
  static Future<UserProfileData> Function()? mockObtenerPerfil;

  /// Hook para pruebas unitarias de publicaciones del usuario
  @visibleForTesting
  static Future<List<Map<String, dynamic>>> Function()? mockObtenerSpots;

  /// Hook para pruebas unitarias de cierre de sesión
  @visibleForTesting
  static Future<void> Function()? mockSignOut;

  /// Guarda los datos de sesión y perfil en shared_preferences
  static Future<void> guardarSesionLocal({
    required String userId,
    required String email,
    required String name,
    int role = 1,
    bool suspended = false,
    String avatar = '',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('sesion_activa', true);
      await prefs.setString('user_id', userId);
      await prefs.setString('user_email', email);
      await prefs.setString('user_name', name);
      await prefs.setInt('user_role', role);
      await prefs.setBool('user_suspended', suspended);
      await prefs.setString('user_avatar', avatar);
    } catch (e) {
      debugPrint('Error al guardar sesión local en shared_preferences: $e');
    }
  }

  /// Limpia las claves de sesión en shared_preferences al cerrar sesión
  static Future<void> borrarSesionLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('sesion_activa');
      await prefs.remove('user_id');
      await prefs.remove('user_email');
      await prefs.remove('user_name');
      await prefs.remove('user_role');
      await prefs.remove('user_suspended');
      await prefs.remove('user_avatar');
    } catch (e) {
      debugPrint('Error al borrar sesión local en shared_preferences: $e');
    }
  }

  /// Lee los datos de sesión y perfil desde shared_preferences cuando no hay conexión
  static Future<UserProfileData> _obtenerPerfilDesdeCacheOpredeterminado({User? fallbackUser}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedName = prefs.getString('user_name');
      final cachedEmail = prefs.getString('user_email');
      final cachedId = prefs.getString('user_id');
      final cachedRole = prefs.getInt('user_role') ?? 1;
      final cachedAvatar = prefs.getString('user_avatar');

      if (cachedName != null || cachedEmail != null || cachedId != null) {
        String rolNombre = 'Vecino';
        if (cachedRole == 3) {
          rolNombre = 'Administrador';
        } else if (cachedRole == 2) {
          rolNombre = 'Vendedor';
        }

        return UserProfileData(
          id: cachedId ?? fallbackUser?.id ?? 'usuario_offline',
          nombre: cachedName ?? fallbackUser?.userMetadata?['full_name']?.toString() ?? 'Usuario',
          correo: cachedEmail ?? fallbackUser?.email ?? 'usuario@spotmarket.com',
          fotoPerfil: (cachedAvatar != null && cachedAvatar.isNotEmpty) ? cachedAvatar : null,
          rolNombre: rolNombre,
          reputacion: 5.0,
          fechaRegistro: DateTime.now(),
        );
      }
    } catch (e) {
      debugPrint('Error al leer perfil desde shared_preferences: $e');
    }

    return _defaultProfile;
  }

  /// Obtiene los datos del perfil del usuario autenticado actual desde la tabla 'Usuario'
  static Future<UserProfileData> obtenerPerfil() async {
    if (mockObtenerPerfil != null) {
      return await mockObtenerPerfil!();
    }

    if (!SpotService.isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Retornando perfil predeterminado.');
      return _obtenerPerfilDesdeCacheOpredeterminado();
    }

    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('sesion_activa') == true) {
        return _obtenerPerfilDesdeCacheOpredeterminado();
      }
      debugPrint('No hay usuario autenticado en Supabase. Retornando perfil predeterminado.');
      return _defaultProfile;
    }

    try {
      final response = await client
          .from('usuario')
          .select('*, rol(*)')
          .eq('clave_usuario', currentUser.id)
          .single();

      final perfil = UserProfileData.fromMap(
        response,
        defaultEmail: currentUser.email,
      );

      // Respaldo en shared_preferences para modo offline
      int roleInt = 1;
      final rolVal = response['clave_rol'] ?? response['Clave_rol'];
      if (rolVal is num) {
        roleInt = rolVal.toInt();
      } else if (perfil.esAdmin) {
        roleInt = 3;
      } else if (perfil.esVendedor) {
        roleInt = 2;
      }

      await guardarSesionLocal(
        userId: perfil.id,
        email: perfil.correo,
        name: perfil.nombre,
        role: roleInt,
        suspended: (response['suspendido'] as bool?) ?? false,
        avatar: perfil.fotoPerfil ?? '',
      );

      return perfil;
    } catch (e) {
      debugPrint('Nota al consultar tabla usuario en Supabase: $e');
      // Si falla por falta de internet (SocketException, ClientException, etc.), leer de shared_preferences
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('sesion_activa') == true || prefs.getString('user_name') != null) {
        return _obtenerPerfilDesdeCacheOpredeterminado(fallbackUser: currentUser);
      }

      // Fallback a los metadatos de Supabase Auth si la fila aún no existe en la tabla usuario
      final nombre = currentUser.userMetadata?['full_name']?.toString() ??
          currentUser.email?.split('@').first ??
          'Vecino spotMarket';

      return UserProfileData(
        id: currentUser.id,
        nombre: nombre,
        correo: currentUser.email ?? 'usuario@spotmarket.com',
        fotoPerfil: currentUser.userMetadata?['avatar_url']?.toString(),
        rolNombre: 'Vecino',
        reputacion: 5.0,
        fechaRegistro: DateTime.tryParse(currentUser.createdAt) ?? DateTime.now(),
      );
    }
  }

  /// Obtiene las publicaciones propias del usuario autenticado desde la tabla 'spot'
  static Future<List<Map<String, dynamic>>> obtenerSpotsPropios() async {
    if (mockObtenerSpots != null) {
      return await mockObtenerSpots!();
    }

    if (!SpotService.isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Retornando listings predeterminados.');
      return _defaultSpots;
    }

    final currentUser = client.auth.currentUser;
    if (currentUser == null) {
      return _defaultSpots;
    }

    try {
      final response = await client
          .from('spot')
          .select('clave_spot, titulo, precio, foto_url, activo, es_local')
          .eq('clave_usuario', currentUser.id)
          .order('clave_spot', ascending: false);

      final list = response as List<dynamic>;
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    } catch (e) {
      debugPrint('Error al consultar spots del usuario en Supabase: $e');
      return [];
    }
  }

  static const Duration _tiempoMaximo = Duration(seconds: 12);

  /// Obtiene el perfil y los spots propios.
  /// Con conexión consulta Supabase y respalda el resultado en el dispositivo;
  /// si la consulta falla, utiliza la última copia guardada.
  static Future<UserFullProfile> obtenerDatosCompletos() async {
    final currentUser =
    SpotService.isSupabaseInitialized ? client.auth.currentUser : null;

    if (mockObtenerPerfil == null &&
        mockObtenerSpots == null &&
        currentUser != null) {
      try {
        final results = await Future.wait([
          _consultarPerfil(currentUser).timeout(_tiempoMaximo),
          _consultarSpotsPropios(currentUser.id).timeout(_tiempoMaximo),
        ]);
        final perfil = results[0] as UserProfileData;
        final spots = results[1] as List<Map<String, dynamic>>;

        await LocalCache.guardarPerfil(_perfilAMapa(perfil));
        await LocalCache.guardarSpotsPropios(spots);
        return UserFullProfile(perfil: perfil, spots: spots);
      } catch (e) {
        debugPrint('Consulta de perfil fallida, se intenta el caché: $e');
        final perfilCache = await LocalCache.leerPerfil();
        if (perfilCache != null) {
          return UserFullProfile(
            perfil: _perfilDesdeCache(perfilCache),
            spots: await LocalCache.leerSpotsPropios(),
          );
        }
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('sesion_activa') == true || prefs.getString('user_name') != null) {
          final perfilOffline = await _obtenerPerfilDesdeCacheOpredeterminado(fallbackUser: currentUser);
          final spotsOffline = await LocalCache.leerSpotsPropios();
          return UserFullProfile(perfil: perfilOffline, spots: spotsOffline);
        }
      }
    }

    // Sin sesión, en pruebas o sin copia local: verificar shared_preferences antes de defaults
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('sesion_activa') == true) {
      final perfilOffline = await _obtenerPerfilDesdeCacheOpredeterminado();
      final spotsOffline = await LocalCache.leerSpotsPropios();
      return UserFullProfile(
        perfil: perfilOffline,
        spots: spotsOffline.isNotEmpty ? spotsOffline : await obtenerSpotsPropios(),
      );
    }

    final results = await Future.wait([
      obtenerPerfil(),
      obtenerSpotsPropios(),
    ]);

    return UserFullProfile(
      perfil: results[0] as UserProfileData,
      spots: results[1] as List<Map<String, dynamic>>,
    );
  }

  /// Elimina una publicación propia y actualiza la copia local.
  /// Devuelve `null` si la operación fue exitosa o un mensaje de error en caso contrario.
  static Future<String?> eliminarSpot(
      dynamic claveSpot,
      List<Map<String, dynamic>> restantes,
      ) async {
    if (!ConnectivityService.instance.isOnline.value) {
      return 'Esta acción requiere conexión a internet.';
    }
    try {
      await SpotRepository.eliminarSpot(claveSpot);
      await LocalCache.guardarSpotsPropios(restantes);
      try {
        final cacheActivos = await LocalCache.leerSpotsActivos();
        if (cacheActivos.isNotEmpty) {
          final filtrados = cacheActivos
              .where((s) => s.id != claveSpot.toString())
              .toList();
          await LocalCache.guardarSpotsActivos(filtrados);
        }
      } catch (e) {
        debugPrint('Nota al actualizar caché de spots activos: $e');
      }
      return null;
    } catch (e) {
      debugPrint('Error al eliminar la publicación: $e');
      return 'No se pudo eliminar la publicación. Inténtalo de nuevo.';
    }
  }

  static Future<UserProfileData> _consultarPerfil(User usuario) async {
    try {
      final response = await client
          .from('usuario')
          .select('*, rol(*)')
          .eq('clave_usuario', usuario.id)
          .single();
      final perfil = UserProfileData.fromMap(response, defaultEmail: usuario.email);

      int roleInt = 1;
      final rolVal = response['clave_rol'] ?? response['Clave_rol'];
      if (rolVal is num) {
        roleInt = rolVal.toInt();
      } else if (perfil.esAdmin) {
        roleInt = 3;
      } else if (perfil.esVendedor) {
        roleInt = 2;
      }

      await guardarSesionLocal(
        userId: perfil.id,
        email: perfil.correo,
        name: perfil.nombre,
        role: roleInt,
        suspended: (response['suspendido'] as bool?) ?? false,
        avatar: perfil.fotoPerfil ?? '',
      );

      return perfil;
    } catch (e) {
      debugPrint('Error en _consultarPerfil (posible falta de internet): $e');
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('sesion_activa') == true || prefs.getString('user_name') != null) {
        return _obtenerPerfilDesdeCacheOpredeterminado(fallbackUser: usuario);
      }
      rethrow;
    }
  }

  static Future<List<Map<String, dynamic>>> _consultarSpotsPropios(
      String usuarioId,
      ) async {
    final response = await client
        .from('spot')
        .select('clave_spot, titulo, precio, foto_url, activo, es_local')
        .eq('clave_usuario', usuarioId)
        .order('clave_spot', ascending: false);

    final list = response as List<dynamic>;
    return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  static Map<String, dynamic> _perfilAMapa(UserProfileData perfil) => {
    'id': perfil.id,
    'nombre': perfil.nombre,
    'correo': perfil.correo,
    'fotoPerfil': perfil.fotoPerfil,
    'rolNombre': perfil.rolNombre,
    'reputacion': perfil.reputacion,
    'fechaRegistro': perfil.fechaRegistro.toIso8601String(),
  };

  static UserProfileData _perfilDesdeCache(Map<String, dynamic> mapa) {
    return UserProfileData(
      id: (mapa['id'] ?? '').toString(),
      nombre: (mapa['nombre'] ?? 'Usuario').toString(),
      correo: (mapa['correo'] ?? '').toString(),
      fotoPerfil: mapa['fotoPerfil']?.toString(),
      rolNombre: (mapa['rolNombre'] ?? 'Vecino').toString(),
      reputacion:
      double.tryParse((mapa['reputacion'] ?? '5').toString()) ?? 5.0,
      fechaRegistro:
      DateTime.tryParse((mapa['fechaRegistro'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  /// Sincroniza el rol del usuario (Rol 2: Vendedor vs Rol 1: Vecino) respetando Administrador (Rol 3)
  static Future<void> sincronizarRolVendedor({
    required String usuarioId,
    required bool tienePuesto,
  }) async {
    if (!SpotService.isSupabaseInitialized) return;
    try {
      // 1. Consultar rol actual para nunca degradar Administrador
      final userRow = await client
          .from('usuario')
          .select('clave_rol, rol(nombre_rol)')
          .eq('clave_usuario', usuarioId)
          .maybeSingle();

      final currentRole = userRow?['rol']?['nombre_rol']?.toString().toLowerCase() ?? '';
      if (currentRole.contains('admin')) {
        return; // Conservar rol de Administrador intacto
      }

      final rolBuscado = tienePuesto ? 'Vendedor' : 'Vecino';
      final rolRow = await client
          .from('rol')
          .select('clave_rol')
          .ilike('nombre_rol', '%$rolBuscado%')
          .maybeSingle();

      final claveRol = rolRow?['clave_rol'] ?? (tienePuesto ? 2 : 1);
      await client
          .from('usuario')
          .update({'clave_rol': claveRol})
          .eq('clave_usuario', usuarioId);
    } catch (e) {
      debugPrint('Nota al sincronizar rol de usuario: $e');
    }
  }

  /// Cierra la sesión activa en Supabase Auth y borra las credenciales en shared_preferences
  static Future<void> cerrarSesion() async {
    try {
      if (mockSignOut != null) {
        await mockSignOut!();
      } else if (SpotService.isSupabaseInitialized) {
        await client.auth.signOut();
      }
    } catch (e) {
      debugPrint('Nota al cerrar sesión en Supabase: $e');
    } finally {
      await borrarSesionLocal();
    }
  }

  /// Perfil predeterminado para pruebas o modo sin conexión
  static final UserProfileData _defaultProfile = UserProfileData(
    id: 'demo_user',
    nombre: 'Gerardo Hipólito',
    correo: 'gerardo.h@spotmarket.com',
    fotoPerfil: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=300&q=80',
    rolNombre: 'Vecino',
    reputacion: 5.0,
    fechaRegistro: DateTime(2026, 1, 1),
  );

  /// Spots predeterminados para pruebas o modo sin conexión
  static final List<Map<String, dynamic>> _defaultSpots = [
    {
      'Clave_spot': '1',
      'Titulo': 'Taco Food Stand',
      'Precio': 6,
      'Activo': true,
      'es_local': false,
      'foto_url': 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=300&q=80',
      'Fecha_publicacion': '2026-02-01T10:00:00Z',
      'foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=300&q=80',
          'Es_portada': true,
        }
      ],
      'Foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1551782450-a2132b4ba21d?w=300&q=80',
          'Es_portada': true,
        }
      ],
    },
    {
      'Clave_spot': '2',
      'Titulo': 'Vintage Jacket',
      'Precio': 45,
      'Activo': true,
      'es_local': false,
      'foto_url': 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=300&q=80',
      'Fecha_publicacion': '2026-02-02T10:00:00Z',
      'foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=300&q=80',
          'Es_portada': true,
        }
      ],
      'Foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1489987707025-afc232f7ea0f?w=300&q=80',
          'Es_portada': true,
        }
      ],
    },
    {
      'Clave_spot': '3',
      'Titulo': 'Camera Rental',
      'Precio': '25/d',
      'Activo': true,
      'es_local': false,
      'foto_url': 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=300&q=80',
      'Fecha_publicacion': '2026-02-03T10:00:00Z',
      'foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=300&q=80',
          'Es_portada': true,
        }
      ],
      'Foto_spot': [
        {
          'Url_foto': 'https://images.unsplash.com/photo-1516035069371-29a1b244cc32?w=300&q=80',
          'Es_portada': true,
        }
      ],
    },
    {
      'Clave_spot': '4',
      'Titulo': 'Spot 4',
      'Precio': 20,
      'Activo': true,
      'Fecha_publicacion': '2026-02-04T10:00:00Z',
      'foto_spot': [],
      'Foto_spot': [],
    },
    {
      'Clave_spot': '5',
      'Titulo': 'Spot 5',
      'Precio': 30,
      'Activo': true,
      'Fecha_publicacion': '2026-02-05T10:00:00Z',
      'foto_spot': [],
      'Foto_spot': [],
    },
    {
      'Clave_spot': '6',
      'Titulo': 'Spot 6',
      'Precio': 15,
      'Activo': true,
      'Fecha_publicacion': '2026-02-06T10:00:00Z',
      'foto_spot': [],
      'Foto_spot': [],
    },
  ];
}

