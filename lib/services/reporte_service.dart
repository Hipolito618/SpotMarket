import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'spot_service.dart';

/// Servicio para gestión de reportes de chat y moderación en SpotMarket
class ReporteService {
  static SupabaseClient get client => Supabase.instance.client;

  static bool get isSupabaseInitialized => SpotService.isSupabaseInitialized;

  /// Memoria local para pruebas unitarias y modo offline
  static final List<Map<String, dynamic>> _reportesMemory = [];

  /// Hooks para pruebas unitarias
  @visibleForTesting
  static Future<void> Function(Map<String, dynamic>)? mockCrearReporte;

  @visibleForTesting
  static Future<List<Map<String, dynamic>>> Function({String? estado})? mockObtenerReportes;

  @visibleForTesting
  static Future<void> Function(dynamic claveReporte, String nuevoEstado)? mockActualizarEstado;

  @visibleForTesting
  static Future<void> Function(String claveUsuario)? mockSuspenderUsuario;

  /// Reinicia el almacenamiento en memoria (para tests)
  static void resetMemory() {
    _reportesMemory.clear();
    mockCrearReporte = null;
    mockObtenerReportes = null;
    mockActualizarEstado = null;
    mockSuspenderUsuario = null;
  }

  /// Inserta un nuevo reporte en la tabla 'reporte'
  static Future<void> crearReporte({
    required dynamic claveChat,
    required String claveReportante,
    required String claveReportado,
    required String motivo,
    String? detalles,
  }) async {
    final nuevoReporte = <String, dynamic>{
      'clave_chat': claveChat,
      'clave_reportante': claveReportante,
      'clave_reportado': claveReportado,
      'motivo': motivo,
      'detalles': detalles?.trim() ?? '',
      'estado': 'pendiente',
      'fecha_reporte': DateTime.now().toUtc().toIso8601String(),
    };

    if (mockCrearReporte != null) {
      await mockCrearReporte!(nuevoReporte);
      _reportesMemory.insert(0, {
        'clave_reporte': 'mock_rep_${_reportesMemory.length + 1}',
        ...nuevoReporte,
      });
      return;
    }

    if (!isSupabaseInitialized) {
      debugPrint('Supabase no inicializado. Guardando reporte en memoria local.');
      _reportesMemory.insert(0, {
        'clave_reporte': 'local_rep_${_reportesMemory.length + 1}',
        ...nuevoReporte,
      });
      return;
    }

    try {
      await client.from('reporte').insert(nuevoReporte);
    } catch (e) {
      debugPrint('Error al insertar reporte en Supabase: $e');
      // Respaldo en memoria local en caso de error de red
      _reportesMemory.insert(0, {
        'clave_reporte': 'error_rep_${_reportesMemory.length + 1}',
        ...nuevoReporte,
      });
      rethrow;
    }
  }

  /// Consulta la lista de reportes con datos de chat, reportante y reportado
  static Future<List<Map<String, dynamic>>> obtenerReportes({String? estado}) async {
    if (mockObtenerReportes != null) {
      return await mockObtenerReportes!(estado: estado);
    }

    if (!isSupabaseInitialized) {
      if (estado != null && estado.isNotEmpty && estado != 'todos') {
        return _reportesMemory.where((r) => r['estado'] == estado).toList();
      }
      return List<Map<String, dynamic>>.from(_reportesMemory);
    }

    try {
      var query = client.from('reporte').select('''
        *,
        reportante:usuario!reporte_clave_reportante_fkey(clave_usuario, nombre_usuario, foto_perfil, correo_electronico),
        reportado:usuario!reporte_clave_reportado_fkey(clave_usuario, nombre_usuario, foto_perfil, correo_electronico),
        chat:chat(clave_chat, clave_spot, spot(titulo, foto_url))
      ''');

      if (estado != null && estado.isNotEmpty && estado != 'todos') {
        query = query.eq('estado', estado);
      }

      final response = await query.order('fecha_reporte', ascending: false);
      final list = (response as List<dynamic>).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      return list;
    } catch (e) {
      debugPrint('Error al consultar reportes en Supabase: $e. Usando respaldo local.');
      if (estado != null && estado.isNotEmpty && estado != 'todos') {
        return _reportesMemory.where((r) => r['estado'] == estado).toList();
      }
      return List<Map<String, dynamic>>.from(_reportesMemory);
    }
  }

  /// Actualiza el estado de un reporte ('resuelto', 'descartado', 'pendiente')
  static Future<void> actualizarEstadoReporte({
    required dynamic claveReporte,
    required String nuevoEstado,
  }) async {
    if (mockActualizarEstado != null) {
      await mockActualizarEstado!(claveReporte, nuevoEstado);
      for (final r in _reportesMemory) {
        if (r['clave_reporte']?.toString() == claveReporte.toString()) {
          r['estado'] = nuevoEstado;
        }
      }
      return;
    }

    // Actualizar en memoria local
    for (final r in _reportesMemory) {
      if (r['clave_reporte']?.toString() == claveReporte.toString()) {
        r['estado'] = nuevoEstado;
      }
    }

    if (isSupabaseInitialized) {
      try {
        await client
            .from('reporte')
            .update({'estado': nuevoEstado})
            .eq('clave_reporte', claveReporte);
      } catch (e) {
        debugPrint('Error al actualizar estado del reporte en Supabase: $e');
        rethrow;
      }
    }
  }

  /// Suspende o bloquea un usuario reportado
  static Future<void> suspenderUsuario({required String claveUsuario}) async {
    if (mockSuspenderUsuario != null) {
      await mockSuspenderUsuario!(claveUsuario);
      return;
    }

    if (isSupabaseInitialized) {
      try {
        await client
            .from('usuario')
            .update({'activo': false})
            .eq('clave_usuario', claveUsuario);
      } catch (e) {
        debugPrint('Error al suspender usuario en Supabase: $e');
        rethrow;
      }
    }
  }

  /// Agrega reportes de prueba a la memoria local (útil para demo u offline)
  static void agregarReportesDemo() {
    if (_reportesMemory.isNotEmpty) return;
    _reportesMemory.addAll([
      {
        'clave_reporte': 'rep_demo_1',
        'clave_chat': 'chat_demo_101',
        'clave_reportante': 'usr_vecino_1',
        'clave_reportado': 'usr_vendedor_bad',
        'motivo': 'Posible estafa',
        'detalles': 'El vendedor me pidió depósito anticipado y dejó de responder en el punto de encuentro.',
        'estado': 'pendiente',
        'fecha_reporte': DateTime.now().subtract(const Duration(hours: 3)).toUtc().toIso8601String(),
        'reportante': {
          'clave_usuario': 'usr_vecino_1',
          'nombre_usuario': 'Carlos Mendoza',
          'correo_electronico': 'carlos@vecino.com',
          'foto_perfil': null,
        },
        'reportado': {
          'clave_usuario': 'usr_vendedor_bad',
          'nombre_usuario': 'Pedro Sospechoso',
          'correo_electronico': 'pedro@desconocido.com',
          'foto_perfil': null,
        },
        'chat': {
          'clave_chat': 'chat_demo_101',
          'clave_spot': 'spot_101',
          'spot': {
            'titulo': 'Reloj Vintage Oro',
            'foto_url': 'https://images.unsplash.com/photo-1522335789203-aabd1fc54bc9?w=300',
          },
        },
      },
      {
        'clave_reporte': 'rep_demo_2',
        'clave_chat': 'chat_demo_102',
        'clave_reportante': 'usr_vecino_2',
        'clave_reportado': 'usr_spammer_3',
        'motivo': 'Spam o publicidad engañosa',
        'detalles': 'Envía links externos sospechosos en el chat de la venta.',
        'estado': 'pendiente',
        'fecha_reporte': DateTime.now().subtract(const Duration(hours: 12)).toUtc().toIso8601String(),
        'reportante': {
          'clave_usuario': 'usr_vecino_2',
          'nombre_usuario': 'Ana Sofía Ramos',
          'correo_electronico': 'ana@correo.com',
          'foto_perfil': null,
        },
        'reportado': {
          'clave_usuario': 'usr_spammer_3',
          'nombre_usuario': 'Promo Bot',
          'correo_electronico': 'bot@spam.com',
          'foto_perfil': null,
        },
        'chat': {
          'clave_chat': 'chat_demo_102',
          'clave_spot': 'spot_102',
          'spot': {
            'titulo': 'Audífonos Bluetooth',
            'foto_url': 'https://images.unsplash.com/photo-1505740420928-5e560c06d30e?w=300',
          },
        },
      },
      {
        'clave_reporte': 'rep_demo_3',
        'clave_chat': 'chat_demo_103',
        'clave_reportante': 'usr_vecino_3',
        'clave_reportado': 'usr_ofensivo_4',
        'motivo': 'Lenguaje ofensivo o acoso',
        'detalles': 'Insultos tras no llegar a un acuerdo en el precio.',
        'estado': 'resuelto',
        'fecha_reporte': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
        'reportante': {
          'clave_usuario': 'usr_vecino_3',
          'nombre_usuario': 'Luis Fernando',
          'correo_electronico': 'luis@correo.com',
          'foto_perfil': null,
        },
        'reportado': {
          'clave_usuario': 'usr_ofensivo_4',
          'nombre_usuario': 'Usuario Agresivo',
          'correo_electronico': 'agresivo@correo.com',
          'foto_perfil': null,
        },
        'chat': {
          'clave_chat': 'chat_demo_103',
          'clave_spot': 'spot_103',
          'spot': {
            'titulo': 'Mesa de madera plegable',
            'foto_url': null,
          },
        },
      },
    ]);
  }
}
