import 'package:flutter/material.dart';

/// Controlador global que gestiona el modo activo de la aplicación:
/// - Modo Personal (`esModoPuesto == false`): Perfil de vecino/comprador y chats personales.
/// - Modo Perfil de Puesto (`esModoPuesto == true`): Perfil del local y chats exclusivos de ventas.
class BusinessModeController extends ChangeNotifier {
  BusinessModeController._internal();
  static final BusinessModeController instance = BusinessModeController._internal();

  bool _esModoPuesto = false;
  Map<String, dynamic>? _puestoActivo;

  /// Indica si la app se encuentra en modo Perfil de Puesto
  bool get esModoPuesto => _esModoPuesto;

  /// Datos del local/puesto activo vinculado al usuario actual
  Map<String, dynamic>? get puestoActivo => _puestoActivo;

  /// Alterna entre Perfil Personal y Perfil de Puesto
  void alternarModo() {
    _esModoPuesto = !_esModoPuesto;
    notifyListeners();
  }

  /// Establece explícitamente el modo puesto
  void setModoPuesto(bool valor) {
    if (_esModoPuesto != valor) {
      _esModoPuesto = valor;
      notifyListeners();
    }
  }

  /// Establece o actualiza los datos del puesto activo
  void setPuestoActivo(Map<String, dynamic>? puesto) {
    _puestoActivo = puesto;
    notifyListeners();
  }

  /// Restablece el estado para pruebas unitarias
  @visibleForTesting
  void reset() {
    _esModoPuesto = false;
    _puestoActivo = null;
  }
}
