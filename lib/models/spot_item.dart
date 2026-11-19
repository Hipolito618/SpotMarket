import 'package:latlong2/latlong.dart' hide Path;

/// Tipo de puesto o vendedor en spotMarket
enum SpotType {
  /// Local establecido o puesto fijo en la colonia (ej. tamales en la esquina, local comercial)
  localBusiness,

  /// Vendedor particular de segunda mano, bazar móvil o trueque
  reseller,
}

/// Modelo de datos representativo de un artículo o puesto hiperlocal
class SpotItem {
  final String id;
  final String title;
  final double price;
  final SpotType type;
  final String category;
  final String distance;
  final String? exactAddress;
  final List<String>? meetingPoints;
  final String? imageUrl;
  final LatLng? position;
  final String? description;
  final bool isOpen;
  final bool hasDelivery;
  final String? deliveryCost;
  final String? sellerId;
  final int? categoryId;

  const SpotItem({
    required this.id,
    required this.title,
    required this.price,
    required this.type,
    required this.category,
    required this.distance,
    this.exactAddress,
    this.meetingPoints,
    this.imageUrl,
    this.position,
    this.description,
    this.isOpen = true,
    this.hasDelivery = false,
    this.deliveryCost,
    this.sellerId,
    this.categoryId,
  });

  /// Precio con formato estándar en pesos mexicanos
  String get formattedPrice => '\$${price.toStringAsFixed(0)} MXN';

  /// Indica si es un puesto fijo o negocio local
  bool get isLocalBusiness => type == SpotType.localBusiness;

  /// Indica si es un vendedor particular / segunda mano
  bool get isReseller => type == SpotType.reseller;

  /// Nombre limpio y representativo de la categoría (evita defaults 'Antojitos' en favor de la categoría real, 'Puesto' o 'Reventa')
  String get displayCategory {
    final catTrim = category.trim();
    if (catTrim.isNotEmpty && catTrim.toLowerCase() != 'antojitos') {
      return catTrim;
    }
    return isLocalBusiness ? 'Puesto' : 'Reventa';
  }

  /// Coordenadas de latitud y longitud directas
  double? get latitud => position?.latitude;
  double? get longitud => position?.longitude;

  /// Acceso estilo mapa para compatibilidad con consultas y columnas de public.spot
  dynamic operator [](String key) {
    switch (key.toLowerCase()) {
      case 'latitud':
      case 'latitude':
      case 'lat':
        return position?.latitude;
      case 'longitud':
      case 'longitude':
      case 'lng':
        return position?.longitude;
      case 'titulo':
      case 'title':
        return title;
      case 'descripcion':
      case 'description':
        return description;
      case 'direccion':
      case 'direccion_exacta':
      case 'address':
        return exactAddress;
      case 'foto_url':
      case 'imageurl':
        return imageUrl;
      case 'precio':
      case 'price':
        return price;
      case 'es_local':
        return isLocalBusiness;
      case 'clave_spot':
      case 'id':
        return id;
      default:
        return null;
    }
  }
  /// Crea una copia de este SpotItem con valores modificados
  SpotItem copyWith({
    String? id,
    String? title,
    double? price,
    SpotType? type,
    String? category,
    String? distance,
    String? exactAddress,
    List<String>? meetingPoints,
    String? imageUrl,
    LatLng? position,
    String? description,
    bool? isOpen,
    bool? hasDelivery,
    String? deliveryCost,
    String? sellerId,
    int? categoryId,
  }) {
    return SpotItem(
      id: id ?? this.id,
      title: title ?? this.title,
      price: price ?? this.price,
      type: type ?? this.type,
      category: category ?? this.category,
      distance: distance ?? this.distance,
      exactAddress: exactAddress ?? this.exactAddress,
      meetingPoints: meetingPoints ?? this.meetingPoints,
      imageUrl: imageUrl ?? this.imageUrl,
      position: position ?? this.position,
      description: description ?? this.description,
      isOpen: isOpen ?? this.isOpen,
      hasDelivery: hasDelivery ?? this.hasDelivery,
      deliveryCost: deliveryCost ?? this.deliveryCost,
      sellerId: sellerId ?? this.sellerId,
      categoryId: categoryId ?? this.categoryId,
    );
  }

  /// Convierte el spot a un mapa serializable (JSON) para el caché local.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'price': price,
      'type': type.name,
      'category': category,
      'distance': distance,
      'exactAddress': exactAddress,
      'meetingPoints': meetingPoints,
      'imageUrl': imageUrl,
      'lat': position?.latitude,
      'lng': position?.longitude,
      'description': description,
      'isOpen': isOpen,
      'hasDelivery': hasDelivery,
      'deliveryCost': deliveryCost,
      'categoryId': categoryId,
    };
  }

  /// Reconstruye un spot a partir de un mapa generado por [toMap].
  factory SpotItem.fromMap(Map<String, dynamic> map) {
    final lat = (map['lat'] as num?)?.toDouble();
    final lng = (map['lng'] as num?)?.toDouble();

    return SpotItem(
      id: map['id'].toString(),
      title: (map['title'] ?? '').toString(),
      price: (map['price'] as num?)?.toDouble() ?? 0.0,
      type: SpotType.values.firstWhere(
            (t) => t.name == map['type'],
        orElse: () => SpotType.localBusiness,
      ),
      category: (map['category'] ?? '').toString(),
      distance: (map['distance'] ?? '').toString(),
      exactAddress: map['exactAddress'] as String?,
      meetingPoints:
      (map['meetingPoints'] as List?)?.map((e) => e.toString()).toList(),
      imageUrl: map['imageUrl'] as String?,
      position: (lat != null && lng != null) ? LatLng(lat, lng) : null,
      description: map['description'] as String?,
      isOpen: map['isOpen'] as bool? ?? true,
      hasDelivery: map['hasDelivery'] as bool? ?? false,
      deliveryCost: map['deliveryCost'] as String?,
      categoryId: map['categoryId'] as int?,
    );
  }
}

