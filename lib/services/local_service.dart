import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/controllers/business_mode_controller.dart';
import 'spot_service.dart';
import 'user_service.dart';

/// Servicio responsable de gestionar el ciclo de vida de los locales comerciales ("puestos"),
/// su menú de productos ('producto_menu') y el almacenamiento de fotos en el bucket 'locales'.
class LocalService {
  /// Acceso al cliente global de Supabase
  static SupabaseClient get client => Supabase.instance.client;

  /// Verifica si Supabase está inicializado
  static bool get isSupabaseInitialized => SpotService.isSupabaseInitialized;

  // --- HOOKS PARA PRUEBAS UNITARIAS ---
  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(String userId)? mockObtenerLocal;

  @visibleForTesting
  static Future<Map<String, dynamic>> Function({
    required Map<String, dynamic> localData,
    required List<Map<String, dynamic>> menuItems,
    Map<String, dynamic>? localExistente,
  })? mockGuardarLocal;

  @visibleForTesting
  static Future<String?> Function(XFile imagen)? mockSubirImagen;

  // --- MEMORIA LOCAL PARA MODO OFFLINE / PRUEBAS ---
  static Map<String, dynamic>? _localMemoryPuesto;

  /// Limpia los hooks y datos en memoria local para pruebas unitarias
  @visibleForTesting
  static void resetLocalData() {
    mockObtenerLocal = null;
    mockGuardarLocal = null;
    mockSubirImagen = null;
    _localMemoryPuesto = null;
  }

  /// Consulta si el usuario actual ya cuenta con un puesto registrado y activo
  static Future<Map<String, dynamic>?> obtenerLocalUsuario(String userId) async {
    if (mockObtenerLocal != null) {
      return await mockObtenerLocal!(userId);
    }

    if (!isSupabaseInitialized) {
      return _localMemoryPuesto;
    }

    try {
      final response = await client
          .from('spot')
          .select('*, producto_menu(*)')
          .eq('clave_usuario', userId)
          .eq('es_local', true)
          .eq('activo', true)
          .maybeSingle();

      if (response != null) {
        final map = Map<String, dynamic>.from(response);
        return map;
      }
      return null;
    } catch (e) {
      debugPrint('Nota al consultar local del usuario en Supabase: $e');
      return _localMemoryPuesto;
    }
  }

  /// Sube una imagen al bucket 'locales' de Supabase Storage
  static Future<String?> subirImagenLocal(XFile imagen) async {
    if (mockSubirImagen != null) {
      return await mockSubirImagen!(imagen);
    }

    if (!isSupabaseInitialized) {
      return imagen.path;
    }

    final currentUser = client.auth.currentUser;
    final userId = currentUser?.id ?? 'usuario_${DateTime.now().millisecondsSinceEpoch}';
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final extension = imagen.name.contains('.') ? imagen.name.split('.').last.toLowerCase() : 'jpg';
    final fileName = '$userId/${timestamp}_${imagen.name}';

    try {
      final bytes = await imagen.readAsBytes();
      await client.storage.from('locales').uploadBinary(
        fileName,
        bytes,
        fileOptions: FileOptions(
          contentType: 'image/$extension',
          upsert: true,
        ),
      );
      final url = client.storage.from('locales').getPublicUrl(fileName);
      return url;
    } catch (e) {
      debugPrint('Nota al subir a bucket locales: $e. Intentando spots-media...');
      try {
        final bytes = await imagen.readAsBytes();
        await client.storage.from('spots-media').uploadBinary(
          fileName,
          bytes,
          fileOptions: FileOptions(
            contentType: 'image/$extension',
            upsert: true,
          ),
        );
        return client.storage.from('spots-media').getPublicUrl(fileName);
      } catch (e2) {
        debugPrint('Error en fallback de almacenamiento: $e2');
        return imagen.path.startsWith('http')
            ? imagen.path
            : 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500&q=80';
      }
    }
  }

  /// Guarda (Crea o Edita) un local y su lista de platillos en Supabase
  static Future<Map<String, dynamic>> guardarLocal({
    required Map<String, dynamic> localData,
    required List<Map<String, dynamic>> menuItems,
    Map<String, dynamic>? localExistente,
  }) async {
    if (mockGuardarLocal != null) {
      final res = await mockGuardarLocal!(
        localData: localData,
        menuItems: menuItems,
        localExistente: localExistente,
      );
      BusinessModeController.instance.setPuestoActivo(res);
      return res;
    }

    // 1. Resolver foto principal
    String? fotoPrincipalUrl = localData['foto_url']?.toString();
    if (localData['foto_file'] is XFile) {
      final uploaded = await subirImagenLocal(localData['foto_file'] as XFile);
      if (uploaded != null) fotoPrincipalUrl = uploaded;
    }

    // 2. Procesar fotos de cada producto del menú
    final itemsProcesados = <Map<String, dynamic>>[];
    for (final item in menuItems) {
      String? itemFotoUrl = item['foto_url']?.toString();
      if (item['foto_file'] is XFile) {
        final uploadedItem = await subirImagenLocal(item['foto_file'] as XFile);
        if (uploadedItem != null) itemFotoUrl = uploadedItem;
      }

      itemsProcesados.add({
        'nombre': item['nombre'] ?? 'Platillo',
        'precio': (item['precio'] is num) ? (item['precio'] as num).toDouble() : (double.tryParse(item['precio']?.toString() ?? '0') ?? 0.0),
        'descripcion': item['descripcion'] ?? '',
        'foto_url': itemFotoUrl ?? (item['foto_path']?.toString().startsWith('http') == true ? item['foto_path'] : null),
      });
    }

    if (!isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Guardando local en memoria.');
      final isEdit = localExistente != null;
      final claveSpot = isEdit ? localExistente['clave_spot'] : DateTime.now().millisecondsSinceEpoch;

      final resultado = {
        'clave_spot': claveSpot,
        'clave_usuario': 'usuario_local',
        'titulo': localData['titulo'] ?? 'Mi Puesto',
        'direccion': localData['direccion'] ?? 'Dirección local',
        'latitud': localData['latitud'] ?? 22.1565,
        'longitud': localData['longitud'] ?? -100.9855,
        'hace_envios': localData['hace_envios'] == true,
        'precio_envio': localData['precio_envio'],
        'rango_precios': localData['rango_precios'] ?? '\$ Económico',
        'foto_url': fotoPrincipalUrl ?? 'https://images.unsplash.com/photo-1555396273-367ea4eb4db5?w=500&q=80',
        'es_local': true,
        'activo': true,
        'precio': itemsProcesados.isNotEmpty ? itemsProcesados.first['precio'] : 0.0,
        'producto_menu': itemsProcesados.map((i) => Map<String, dynamic>.from(i)..['clave_spot'] = claveSpot).toList(),
      };

      _localMemoryPuesto = resultado;
      BusinessModeController.instance.setPuestoActivo(resultado);
      return resultado;
    }

    final currentUser = client.auth.currentUser;
    final userId = currentUser?.id ?? '00000000-0000-0000-0000-000000000000';

    // Resolver clave_categoria consultando en public.categoria
    dynamic claveCategoria = localData['clave_categoria'];
    if (claveCategoria == null) {
      final tipoPuesto = (localData['tipo_puesto'] ?? 'Puesto de comida').toString();
      final catQuery = tipoPuesto.toLowerCase().contains('bazar') ? 'bazar' : 'comida';
      claveCategoria = await SpotService.obtenerClaveCategoria(catQuery);
    }

    if (localExistente == null) {
      // --- MODO CREACIÓN ---
      final insertSpotData = <String, dynamic>{
        'clave_usuario': userId,
        'titulo': localData['titulo'] ?? 'Local sin nombre',
        'direccion': localData['direccion'] ?? '',
        'latitud': localData['latitud'] ?? 22.1565,
        'longitud': localData['longitud'] ?? -100.9855,
        'hace_envios': localData['hace_envios'] == true,
        'precio_envio':? localData['precio_envio'],
        'rango_precios': localData['rango_precios'] ?? '\$ Económico',
        'foto_url':? fotoPrincipalUrl,
        'es_local': true,
        'activo': true,
        'precio': itemsProcesados.isNotEmpty ? itemsProcesados.first['precio'] : 0.0,
        'clave_categoria': claveCategoria,
      };

      final spotResp = await client
          .from('spot')
          .insert(insertSpotData)
          .select('clave_spot')
          .single();

      final claveSpot = spotResp['clave_spot'];

      // Insertar productos del menú vinculados
      if (itemsProcesados.isNotEmpty) {
        final batch = itemsProcesados.map((item) => {
          'clave_spot': claveSpot,
          'nombre': item['nombre'],
          'precio': item['precio'],
          'descripcion': item['descripcion'],
          'foto_url':? item['foto_url'],
        }).toList();

        await client.from('producto_menu').insert(batch);
      }

      if (fotoPrincipalUrl != null && fotoPrincipalUrl.isNotEmpty) {
        try {
          await client.from('foto_spot').insert({
            'clave_spot': claveSpot,
            'url_foto': fotoPrincipalUrl,
            'es_portada': true,
            'orden': 1,
          });
        } catch (e) {
          debugPrint('Nota al registrar foto_spot del local: $e');
        }
      }

      final localCreado = {
        ...insertSpotData,
        'clave_spot': claveSpot,
        'producto_menu': itemsProcesados,
      };

      // Sincronizar Rol 2 (Vendedor) en Supabase para el usuario que crea el puesto
      await UserService.sincronizarRolVendedor(usuarioId: userId, tienePuesto: true);

      _localMemoryPuesto = localCreado;
      BusinessModeController.instance.setPuestoActivo(localCreado);
      return localCreado;
    } else {
      // --- MODO EDICIÓN ---
      final claveSpot = localExistente['clave_spot'];

      final updateSpotData = <String, dynamic>{
        'titulo': localData['titulo'] ?? localExistente['titulo'],
        'direccion': localData['direccion'] ?? localExistente['direccion'],
        'latitud': localData['latitud'] ?? localExistente['latitud'],
        'longitud': localData['longitud'] ?? localExistente['longitud'],
        'hace_envios': localData['hace_envios'] == true,
        'precio_envio': localData['precio_envio'],
        'rango_precios': localData['rango_precios'] ?? localExistente['rango_precios'],
        'foto_url':? fotoPrincipalUrl,
        'es_local': true,
        'activo': true,
        'clave_categoria': claveCategoria,
      };

      await client.from('spot').update(updateSpotData).eq('clave_spot', claveSpot);

      // Sincronizar productos del menú: eliminar anteriores y reinsertar vigentes
      try {
        await client.from('producto_menu').delete().eq('clave_spot', claveSpot);
        if (itemsProcesados.isNotEmpty) {
          final batch = itemsProcesados.map((item) => {
            'clave_spot': claveSpot,
            'nombre': item['nombre'],
            'precio': item['precio'],
            'descripcion': item['descripcion'],
            if (item['foto_url'] != null) 'foto_url': item['foto_url'],
          }).toList();

          await client.from('producto_menu').insert(batch);
        }
      } catch (e) {
        debugPrint('Nota al sincronizar producto_menu en Supabase: $e');
      }

      final localActualizado = {
        ...localExistente,
        ...updateSpotData,
        'clave_spot': claveSpot,
        'producto_menu': itemsProcesados,
      };

      _localMemoryPuesto = localActualizado;
      BusinessModeController.instance.setPuestoActivo(localActualizado);
      return localActualizado;
    }
  }
}
