/// Modelo de datos para los mensajes de una conversación en spotMarket
class ChatMessage {
  final dynamic claveMensaje;
  final dynamic claveChat;
  final String claveEmisor;
  final String contenido;
  final String? urlAdjunto;
  final DateTime fechaEnvio;
  final bool leido;

  const ChatMessage({
    required this.claveMensaje,
    required this.claveChat,
    required this.claveEmisor,
    required this.contenido,
    this.urlAdjunto,
    required this.fechaEnvio,
    this.leido = false,
  });

  /// Determina si el mensaje fue enviado por el usuario actual
  bool esMio(String? currentUserId) {
    if (currentUserId == null || currentUserId.isEmpty) return false;
    return claveEmisor.toLowerCase().trim() == currentUserId.toLowerCase().trim();
  }

  /// Indica si el mensaje incluye una imagen o archivo adjunto
  bool get tieneAdjunto => urlAdjunto != null && urlAdjunto!.trim().isNotEmpty;

  /// Formato de hora estándar de la conversación (ej. '12:10 PM')
  String get formatoHora {
    final local = fechaEnvio.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  /// Construye una instancia a partir de un mapa de Supabase o memoria
  factory ChatMessage.fromMap(Map<String, dynamic> map) {
    final rawDate = map['fecha_envio'] ?? map['created_at'] ?? map['fecha'];
    DateTime date;
    if (rawDate is DateTime) {
      date = rawDate;
    } else if (rawDate != null) {
      date = DateTime.tryParse(rawDate.toString()) ?? DateTime.now();
    } else {
      date = DateTime.now();
    }

    return ChatMessage(
      claveMensaje: map['clave_mensaje'] ?? map['id'] ?? 'msg_${DateTime.now().microsecondsSinceEpoch}',
      claveChat: map['clave_chat'] ?? map['chat_id'] ?? 0,
      claveEmisor: (map['clave_emisor'] ?? map['sender_id'] ?? '').toString(),
      contenido: (map['contenido'] ?? map['content'] ?? map['mensaje'] ?? '').toString(),
      urlAdjunto: map['url_adjunto']?.toString() ?? map['attachment_url']?.toString(),
      fechaEnvio: date,
      leido: map['leido'] == true,
    );
  }

  /// Convierte la instancia a un mapa serializable para Supabase
  Map<String, dynamic> toMap() {
    return {
      if (claveMensaje != null) 'clave_mensaje': claveMensaje,
      'clave_chat': claveChat,
      'clave_emisor': claveEmisor,
      'contenido': contenido,
      if (urlAdjunto != null) 'url_adjunto': urlAdjunto,
      'fecha_envio': fechaEnvio.toUtc().toIso8601String(),
      'leido': leido,
    };
  }
}

