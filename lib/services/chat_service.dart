import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'spot_service.dart';

/// Servicio responsable de gestionar salas de chat ('chat'), flujo de mensajes
/// en tiempo real ('mensaje') y almacenamiento de archivos adjuntos en Supabase Storage.
class ChatService {
  /// Acceso al cliente global de Supabase
  static SupabaseClient get client => Supabase.instance.client;

  /// Verifica si Supabase ha sido inicializado correctamente
  static bool get isSupabaseInitialized => SpotService.isSupabaseInitialized;

  // --- HOOKS PARA PRUEBAS UNITARIAS ---

  @visibleForTesting
  static Stream<List<Map<String, dynamic>>> Function(dynamic claveChat)? mockStreamMensajes;

  @visibleForTesting
  static Future<Map<String, dynamic>> Function({
    required dynamic claveSpot,
    required dynamic claveVendedor,
    required String claveComprador,
  })? mockObtenerOCrearChat;

  @visibleForTesting
  static Future<void> Function({
    required dynamic claveChat,
    required String claveEmisor,
    required String contenido,
    String? urlAdjunto,
  })? mockEnviarMensaje;

  @visibleForTesting
  static Future<String?> Function(XFile imagen)? mockSubirAdjunto;

  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(dynamic claveSpot)? mockObtenerDetallesSpot;

  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(dynamic claveUsuario)? mockObtenerDetallesUsuario;

  @visibleForTesting
  static Future<List<Map<String, dynamic>>> Function({String? userId, dynamic claveSpotFiltro})? mockObtenerChats;

  // --- MEMORIA LOCAL PARA MODO OFFLINE / TESTS ---
  static final Map<String, List<Map<String, dynamic>>> _localMessagesMemory = {};
  static final Map<String, StreamController<List<Map<String, dynamic>>>> _localControllers = {};

  /// Restablece la memoria local y los hooks de prueba
  @visibleForTesting
  static void resetLocalData() {
    for (final controller in _localControllers.values) {
      controller.close();
    }
    _localControllers.clear();
    _localMessagesMemory.clear();
    mockStreamMensajes = null;
    mockObtenerOCrearChat = null;
    mockEnviarMensaje = null;
    mockSubirAdjunto = null;
    mockObtenerDetallesSpot = null;
    mockObtenerDetallesUsuario = null;
    mockObtenerChats = null;
  }

  /// Valida si una cadena cumple con la sintaxis estricta de UUID (RFC 4122)
  static bool isValidUuid(String? value) {
    if (value == null) return false;
    final trimmed = value.trim();
    if (trimmed.length != 36) return false;
    return RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
        .hasMatch(trimmed);
  }

  /// Obtiene o crea la conversación ('chat') para un spot específico entre comprador y vendedor
  static Future<Map<String, dynamic>> obtenerOCrearChat({
    required dynamic claveSpot,
    required dynamic claveVendedor,
    String? claveComprador,
  }) async {
    final resolvedComprador = claveComprador ??
        (isSupabaseInitialized ? client.auth.currentUser?.id : null) ??
        '00000000-0000-0000-0000-000000000000';

    if (mockObtenerOCrearChat != null) {
      return await mockObtenerOCrearChat!(
        claveSpot: claveSpot,
        claveVendedor: claveVendedor,
        claveComprador: resolvedComprador,
      );
    }

    if (!isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Creando sala de chat local de respaldo.');
      final digits = claveSpot.toString().replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
      final padded = (digits.isEmpty ? '1' : digits).padLeft(12, '0');
      final validLocalUuid =
          '00000000-0000-0000-0000-${padded.length > 12 ? padded.substring(padded.length - 12) : padded}';
      return {
        'clave_chat': validLocalUuid,
        'clave_spot': claveSpot,
        'clave_comprador': resolvedComprador,
        'clave_vendedor': claveVendedor.toString(),
        'fecha_creacion': DateTime.now().toIso8601String(),
      };
    }

    final spotId = claveSpot is num ? claveSpot.toInt() : (int.tryParse(claveSpot.toString()) ?? claveSpot);
    var resolvedVendedor = claveVendedor?.toString().trim();

    // Si claveVendedor no es un UUID válido (o es nulo), resolver desde la tabla 'spot'
    if ((resolvedVendedor == null || !isValidUuid(resolvedVendedor)) && spotId != null) {
      try {
        final spotRow = await client
            .from('spot')
            .select('clave_usuario')
            .eq('clave_spot', spotId)
            .maybeSingle();
        if (spotRow != null && spotRow['clave_usuario'] != null) {
          resolvedVendedor = spotRow['clave_usuario'].toString().trim();
        }
      } catch (e) {
        debugPrint('No se pudo resolver clave_vendedor desde spot: $e');
      }
    }

    // 2.a) Busca si ya existe una sala en la tabla 'chat' que coincida con 'clave_spot' y 'clave_comprador'
    final existingChat = await client
        .from('chat')
        .select('clave_chat')
        .eq('clave_spot', spotId)
        .eq('clave_comprador', resolvedComprador)
        .maybeSingle();

    // 2.b) Si existe, utiliza ese 'clave_chat' (UUID).
    if (existingChat != null && existingChat['clave_chat'] != null) {
      final chatId = existingChat['clave_chat'].toString();
      if (isValidUuid(chatId)) {
        return {
          'clave_chat': chatId,
          'clave_spot': spotId,
          'clave_comprador': resolvedComprador,
          'clave_vendedor': resolvedVendedor ?? '',
        };
      }
    }

    // Si el usuario actual es el vendedor, revisar si ya existe la sala como vendedor
    if (resolvedVendedor != null && isValidUuid(resolvedVendedor)) {
      final existingSeller = await client
          .from('chat')
          .select('clave_chat')
          .eq('clave_spot', spotId)
          .eq('clave_vendedor', resolvedComprador)
          .maybeSingle();
      if (existingSeller != null && existingSeller['clave_chat'] != null) {
        final sellerChatId = existingSeller['clave_chat'].toString();
        if (isValidUuid(sellerChatId)) {
          return {
            'clave_chat': sellerChatId,
            'clave_spot': spotId,
            'clave_comprador': resolvedComprador,
            'clave_vendedor': resolvedVendedor,
          };
        }
      }
    }

    // 2.c) Si NO existe (devuelve null), crea la sala en Supabase antes de enviar mensajes o suscribirse al stream:
    final nuevoChat = await client.from('chat').insert({
      'clave_spot': spotId,
      'clave_comprador': resolvedComprador,
      'clave_vendedor': resolvedVendedor,
    }).select('clave_chat').single();

    final chatId = nuevoChat['clave_chat']?.toString();
    if (chatId == null || !isValidUuid(chatId)) {
      throw Exception('Supabase no retornó un UUID válido para clave_chat');
    }

    return {
      'clave_chat': chatId,
      'clave_spot': spotId,
      'clave_comprador': resolvedComprador,
      'clave_vendedor': resolvedVendedor ?? '',
    };
  }

  /// Escucha el flujo de mensajes en tiempo real para una sala dada
  static Stream<List<Map<String, dynamic>>> obtenerStreamMensajes(dynamic claveChat) {
    if (mockStreamMensajes != null) {
      return mockStreamMensajes!(claveChat);
    }

    final chatStr = claveChat?.toString().trim();
    if (chatStr == null || chatStr.isEmpty || chatStr.startsWith('fallback_')) {
      return const Stream.empty();
    }

    if (!isSupabaseInitialized) {
      if (!_localControllers.containsKey(chatStr) || _localControllers[chatStr]!.isClosed) {
        _localControllers[chatStr] = StreamController<List<Map<String, dynamic>>>.broadcast();
        // Emitir estado inicial tras el siguiente frame de evento
        Future.microtask(() {
          if (_localControllers.containsKey(chatStr) && !_localControllers[chatStr]!.isClosed) {
            _localControllers[chatStr]!.add(List<Map<String, dynamic>>.from(_localMessagesMemory[chatStr] ?? []));
          }
        });
      }
      return _localControllers[chatStr]!.stream;
    }

    return client
        .from('mensaje')
        .stream(primaryKey: ['num_consecutiva'])
        .eq('clave_chat', chatStr)
        .order('num_consecutiva', ascending: false);
  }

  /// Envía e inserta un mensaje de texto o foto en la tabla 'mensaje'
  static Future<void> enviarMensaje({
    required dynamic claveChat,
    required String claveEmisor,
    required String contenido,
    String? urlAdjunto,
  }) async {
    if (mockEnviarMensaje != null) {
      return await mockEnviarMensaje!(
        claveChat: claveChat,
        claveEmisor: claveEmisor,
        contenido: contenido,
        urlAdjunto: urlAdjunto,
      );
    }

    final chatStr = claveChat?.toString().trim();
    // 3. Valida que 'clave_chat' no sea nulo ni contenga el prefijo 'fallback_'
    if (chatStr == null || chatStr.isEmpty || chatStr.startsWith('fallback_')) {
      throw ArgumentError('clave_chat no es un UUID válido ni puede contener identificadores sintéticos: "$claveChat"');
    }

    // Payload verificado para la tabla 'mensaje'
    final nuevoMensaje = <String, dynamic>{
      'clave_chat': chatStr,
      'clave_emisor': claveEmisor,
      'contenido': contenido,
      if (urlAdjunto != null && urlAdjunto.isNotEmpty) 'url_adjunto': urlAdjunto,
      'fecha_envio': DateTime.now().toUtc().toIso8601String(),
    };

    if (!isSupabaseInitialized) {
      final msgWithId = Map<String, dynamic>.from(nuevoMensaje)
        ..['clave_mensaje'] = 'local_msg_${DateTime.now().microsecondsSinceEpoch}'
        ..['leido'] = false;
      _localMessagesMemory.putIfAbsent(chatStr, () => []);
      _localMessagesMemory[chatStr]!.add(msgWithId);

      if (_localControllers.containsKey(chatStr) && !_localControllers[chatStr]!.isClosed) {
        _localControllers[chatStr]!.add(List<Map<String, dynamic>>.from(_localMessagesMemory[chatStr]!));
      }
      return;
    }

    await client.from('mensaje').insert({
      'clave_chat': chatStr,
      'clave_emisor': claveEmisor,
      'contenido': contenido,
      if (urlAdjunto != null && urlAdjunto.isNotEmpty) 'url_adjunto': urlAdjunto,
      'fecha_envio': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Sube un archivo adjunto a Supabase Storage (bucket 'spots-media')
  static Future<String?> subirAdjunto(XFile imagen) async {
    if (mockSubirAdjunto != null) {
      return await mockSubirAdjunto!(imagen);
    }

    final urls = await SpotService.subirImagenesStorage([imagen]);
    return urls.isNotEmpty ? urls.first : null;
  }

  /// Obtiene los detalles de un spot (título, precio y fotos) desde Supabase
  static Future<Map<String, dynamic>?> obtenerDetallesSpot(dynamic claveSpot) async {
    if (mockObtenerDetallesSpot != null) {
      return await mockObtenerDetallesSpot!(claveSpot);
    }

    if (!isSupabaseInitialized) return null;

    try {
      final spotId = claveSpot is num ? claveSpot.toInt() : (int.tryParse(claveSpot.toString()) ?? claveSpot);
      final response = await client
          .from('spot')
          .select('*, foto_spot(*)')
          .eq('clave_spot', spotId)
          .maybeSingle();

      return response != null ? Map<String, dynamic>.from(response) : null;
    } catch (e) {
      debugPrint('Nota al consultar detalles de spot en Supabase: $e');
      return null;
    }
  }

  /// Obtiene los detalles del perfil del vendedor desde Supabase
  static Future<Map<String, dynamic>?> obtenerDetallesUsuario(dynamic claveUsuario) async {
    if (mockObtenerDetallesUsuario != null) {
      return await mockObtenerDetallesUsuario!(claveUsuario);
    }

    if (!isSupabaseInitialized) return null;

    try {
      final response = await client
          .from('usuario')
          .select('*, rol(*)')
          .eq('clave_usuario', claveUsuario)
          .maybeSingle();

      return response != null ? Map<String, dynamic>.from(response) : null;
    } catch (e) {
      debugPrint('Nota al consultar usuario vendedor en Supabase: $e');
      return null;
    }
  }

  /// Obtiene todas las conversaciones donde el usuario participa como comprador o vendedor
  /// con soporte para filtrado específico por spot (caso vendedor).
  static Future<List<Map<String, dynamic>>> obtenerChatsUsuario({
    String? userId,
    dynamic claveSpotFiltro,
  }) async {
    final currentUserId = userId ??
        (isSupabaseInitialized ? client.auth.currentUser?.id : null) ??
        'usuario_actual_local';

    if (mockObtenerChats != null) {
      return await mockObtenerChats!(
        userId: currentUserId,
        claveSpotFiltro: claveSpotFiltro,
      );
    }

    if (!isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Retornando chats locales.');
      return _obtenerChatsLocales(currentUserId, claveSpotFiltro);
    }

    try {
      var query = client.from('chat').select('''
        *,
        spot(*, foto_spot(*)),
        comprador:usuario!clave_comprador(*),
        vendedor:usuario!clave_vendedor(*),
        mensaje(*)
      ''').or('clave_comprador.eq.$currentUserId,clave_vendedor.eq.$currentUserId');

      if (claveSpotFiltro != null) {
        final spotId = claveSpotFiltro is num
            ? claveSpotFiltro.toInt()
            : (int.tryParse(claveSpotFiltro.toString()) ?? claveSpotFiltro);
        query = query.eq('clave_spot', spotId);
      }

      final response = await query.order('fecha_creacion', ascending: false);
      final list = response as List<dynamic>;
      return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
    } catch (e) {
      debugPrint('Nota al consultar chats con joins en Supabase: $e. Intentando consulta simplificada.');
      try {
        var simpleQuery = client
            .from('chat')
            .select('*')
            .or('clave_comprador.eq.$currentUserId,clave_vendedor.eq.$currentUserId');
        if (claveSpotFiltro != null) {
          final spotId = claveSpotFiltro is num
              ? claveSpotFiltro.toInt()
              : (int.tryParse(claveSpotFiltro.toString()) ?? claveSpotFiltro);
          simpleQuery = simpleQuery.eq('clave_spot', spotId);
        }
        final simpleResponse = await simpleQuery;
        final list = simpleResponse as List<dynamic>;
        return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
      } catch (e2) {
        debugPrint('Error en consulta de respaldo de chats: $e2');
        return _obtenerChatsLocales(currentUserId, claveSpotFiltro);
      }
    }
  }

  /// Retorna un conjunto de conversaciones de respaldo para modo offline o pruebas
  static List<Map<String, dynamic>> _obtenerChatsLocales(String userId, dynamic claveSpotFiltro) {
    final defaultChats = [
      {
        'clave_chat': '00000000-0000-0000-0000-000000000101',
        'clave_spot': 1,
        'clave_comprador': 'usuario_comprador_demo',
        'clave_vendedor': 'usuario_vendedor_demo',
        'fecha_creacion': DateTime.now().subtract(const Duration(minutes: 45)).toIso8601String(),
        'spot': {
          'clave_spot': 1,
          'titulo': 'Vintage Jacket Denim',
          'precio': 45.0,
          'foto_spot': [
            {'url_foto': 'https://images.unsplash.com/photo-1551028719-00167b16eac5?w=200', 'es_portada': true}
          ],
        },
        'comprador': {
          'clave_usuario': 'usuario_comprador_demo',
          'nombre_usuario': 'Carlos Gómez',
          'foto_perfil': null,
          'rol': {'nombre_rol': 'Vecino'},
        },
        'vendedor': {
          'clave_usuario': 'usuario_vendedor_demo',
          'nombre_usuario': 'Laura',
          'foto_perfil': null,
          'rol': {'nombre_rol': 'Vendedor'},
        },
        'mensaje': [
          {
            'clave_mensaje': 1,
            'contenido': 'Hi! Yes, it\'s still available. I can meet you near the park.',
            'fecha_envio': DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String(),
            'leido': false,
            'clave_emisor': 'usuario_vendedor_demo',
          }
        ],
      },
    ];

    if (claveSpotFiltro != null) {
      return defaultChats.where((c) => c['clave_spot'].toString() == claveSpotFiltro.toString()).toList();
    }
    return defaultChats;
  }
}
