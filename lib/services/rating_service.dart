import 'package:flutter/foundation.dart';

import 'spot_service.dart';

class RatingSummary {
  const RatingSummary({required this.average, required this.count});

  final double average;
  final int count;

  factory RatingSummary.fromRatings(Iterable<Object?> ratings) {
    final values = ratings
        .map(
          (value) =>
              value is num ? value.toDouble() : double.tryParse('$value'),
        )
        .whereType<double>()
        .where((value) => value >= 1 && value <= 5)
        .toList();
    if (values.isEmpty) return const RatingSummary(average: 0, count: 0);

    return RatingSummary(
      average: values.reduce((a, b) => a + b) / values.length,
      count: values.length,
    );
  }
}

class RatingReview {
  const RatingReview({
    required this.rating,
    required this.comment,
    required this.date,
    required this.buyerName,
    required this.spotTitle,
  });

  final int rating;
  final String? comment;
  final DateTime? date;
  final String buyerName;
  final String spotTitle;
}

class RatingService {
  @visibleForTesting
  static Future<void> Function({
    required String chatId,
    required int rating,
    String? comment,
  })?
  mockSubmitRating;

  @visibleForTesting
  static Future<Map<String, dynamic>?> Function(String chatId)?
  mockGetChatRating;

  @visibleForTesting
  static Future<RatingSummary> Function(String sellerId)? mockGetSellerSummary;
  @visibleForTesting
  static Future<List<RatingReview>> Function(String sellerId)?
  mockGetSellerReviews;
  @visibleForTesting
  static Future<RatingSummary> Function(String spotId)? mockGetSpotSummary;
  @visibleForTesting
  static Future<List<RatingReview>> Function(String spotId, String spotTitle)?
  mockGetSpotReviews;

  static Future<void> submitRating({
    required String chatId,
    required int rating,
    String? comment,
  }) async {
    if (rating < 1 || rating > 5) {
      throw ArgumentError.value(rating, 'rating', 'Debe estar entre 1 y 5.');
    }

    if (mockSubmitRating != null) {
      await mockSubmitRating!(chatId: chatId, rating: rating, comment: comment);
      return;
    }

    if (!SpotService.isSupabaseInitialized ||
        SpotService.client.auth.currentUser == null) {
      throw StateError('Inicia sesión para calificar al vendedor.');
    }

    await SpotService.client.rpc(
      'calificar_vendedor',
      params: {
        'p_clave_chat': chatId,
        'p_puntuacion': rating,
        'p_comentario': comment?.trim().isEmpty == true
            ? null
            : comment?.trim(),
      },
    );
  }

  static Future<Map<String, dynamic>?> getChatRating(String chatId) async {
    if (mockGetChatRating != null) return mockGetChatRating!(chatId);
    if (!SpotService.isSupabaseInitialized) return null;

    final response = await SpotService.client
        .from('calificacion')
        .select(
          'clave_calificacion, puntuacion, comentario, fecha_calificacion',
        )
        .eq('clave_chat', chatId)
        .maybeSingle();
    return response == null ? null : Map<String, dynamic>.from(response);
  }

  static Future<RatingSummary> getSellerSummary(String sellerId) async {
    if (mockGetSellerSummary != null) {
      return mockGetSellerSummary!(sellerId);
    }
    if (!SpotService.isSupabaseInitialized) {
      return const RatingSummary(average: 0, count: 0);
    }

    try {
      final response = await SpotService.client
          .from('calificacion')
          .select('puntuacion, chat!inner(clave_vendedor)')
          .eq('chat.clave_vendedor', sellerId);
      return RatingSummary.fromRatings(
        (response as List<dynamic>).map(
          (row) => (row as Map<String, dynamic>)['puntuacion'],
        ),
      );
    } catch (error) {
      debugPrint('No se pudo consultar la reputación del vendedor: $error');
      rethrow;
    }
  }

  static Future<List<RatingReview>> getSellerReviews(String sellerId) async {
    if (mockGetSellerReviews != null) {
      return mockGetSellerReviews!(sellerId);
    }
    if (!SpotService.isSupabaseInitialized) return const [];

    try {
      final response = await SpotService.client
          .from('calificacion')
          .select(
            'puntuacion, comentario, fecha_calificacion, '
            'chat!inner(clave_vendedor, clave_spot, clave_comprador)',
          )
          .eq('chat.clave_vendedor', sellerId)
          .order('fecha_calificacion', ascending: false);
      final rows = (response as List<dynamic>)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      if (rows.isEmpty) return const [];

      final chats = rows
          .map((row) => Map<String, dynamic>.from(row['chat'] as Map))
          .toList();
      final buyerIds = chats
          .map((chat) => chat['clave_comprador'].toString())
          .toSet()
          .toList();
      final spotIds = chats
          .map((chat) => chat['clave_spot'].toString())
          .toSet()
          .toList();

      final users = await SpotService.client
          .from('usuario')
          .select('clave_usuario, nombre_usuario')
          .inFilter('clave_usuario', buyerIds);
      final spots = await SpotService.client
          .from('spot')
          .select('clave_spot, titulo')
          .inFilter('clave_spot', spotIds);
      final userNames = {
        for (final user in users)
          user['clave_usuario'].toString(): user['nombre_usuario'].toString(),
      };
      final spotTitles = {
        for (final spot in spots)
          spot['clave_spot'].toString(): spot['titulo'].toString(),
      };

      return List<RatingReview>.generate(rows.length, (index) {
        final row = rows[index];
        final chat = chats[index];
        final dateValue = row['fecha_calificacion'];
        return RatingReview(
          rating: (row['puntuacion'] as num).toInt(),
          comment: row['comentario'] as String?,
          date: dateValue == null ? null : DateTime.tryParse('$dateValue'),
          buyerName:
              userNames[chat['clave_comprador'].toString()] ?? 'Comprador',
          spotTitle: spotTitles[chat['clave_spot'].toString()] ?? 'Producto',
        );
      });
    } catch (error) {
      debugPrint('No se pudieron consultar las reseñas del vendedor: $error');
      rethrow;
    }
  }

  static Future<RatingSummary> getSpotSummary(String spotId) async {
    if (mockGetSpotSummary != null) return mockGetSpotSummary!(spotId);
    if (!SpotService.isSupabaseInitialized) {
      return const RatingSummary(average: 0, count: 0);
    }

    try {
      final response = await SpotService.client
          .from('calificacion')
          .select('puntuacion, chat!inner(clave_spot)')
          .eq('chat.clave_spot', spotId);
      return RatingSummary.fromRatings(
        (response as List<dynamic>).map(
          (row) => (row as Map<String, dynamic>)['puntuacion'],
        ),
      );
    } catch (error) {
      debugPrint('No se pudo consultar la calificación del producto: $error');
      rethrow;
    }
  }

  static Future<List<RatingReview>> getSpotReviews({
    required String spotId,
    required String spotTitle,
  }) async {
    if (mockGetSpotReviews != null) {
      return mockGetSpotReviews!(spotId, spotTitle);
    }
    if (!SpotService.isSupabaseInitialized) return const [];

    try {
      final response = await SpotService.client
          .from('calificacion')
          .select(
            'puntuacion, comentario, fecha_calificacion, '
            'chat!inner(clave_comprador)',
          )
          .eq('chat.clave_spot', spotId)
          .order('fecha_calificacion', ascending: false);
      final rows = (response as List<dynamic>)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      if (rows.isEmpty) return const [];

      final buyerIds = rows
          .map(
            (row) => (row['chat'] as Map<String, dynamic>)['clave_comprador']
                .toString(),
          )
          .toSet()
          .toList();
      final users = await SpotService.client
          .from('usuario')
          .select('clave_usuario, nombre_usuario')
          .inFilter('clave_usuario', buyerIds);
      final userNames = {
        for (final user in users)
          user['clave_usuario'].toString(): user['nombre_usuario'].toString(),
      };

      return rows.map((row) {
        final chat = row['chat'] as Map<String, dynamic>;
        final buyerId = chat['clave_comprador'].toString();
        final dateValue = row['fecha_calificacion'];
        return RatingReview(
          rating: (row['puntuacion'] as num).toInt(),
          comment: row['comentario'] as String?,
          date: dateValue == null ? null : DateTime.tryParse('$dateValue'),
          buyerName: userNames[buyerId] ?? 'Comprador',
          spotTitle: spotTitle,
        );
      }).toList();
    } catch (error) {
      debugPrint('No se pudieron consultar las reseñas del producto: $error');
      rethrow;
    }
  }
}
