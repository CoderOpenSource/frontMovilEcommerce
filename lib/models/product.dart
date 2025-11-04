// lib/models/product.dart
class Product {
  final int id;
  final String nombre;
  final String? descripcion;
  final String codigoBarra;
  final double precioUnitario;
  final double? precioConDescuento;
  final double? porcentajeDescuento;
  final String? categoriaNombre;
  final int cantidadStock;
  final bool estado;
  final String? unidadMedida;
  final String? marcaNombre;
  final List<ProductImage> imagenes;
  final List<ProductModel3D> modelos3d;

  Product({
    required this.id,
    required this.nombre,
    required this.codigoBarra,
    required this.precioUnitario,
    required this.cantidadStock,
    required this.estado,
    this.descripcion,
    this.precioConDescuento,
    this.porcentajeDescuento,
    this.categoriaNombre,
    this.unidadMedida,
    this.marcaNombre,
    this.imagenes = const [],
    this.modelos3d = const [],
  });

  factory Product.fromJson(Map<String, dynamic> j) {
    final marca = j['marca'];
    final imgs = (j['imagenes'] as List?) ?? const [];
    final m3d  = (j['modelos3d'] as List?) ?? const [];

    return Product(
      id: _toInt(j['id']) ?? 0,
      nombre: _toStr(j['nombre']) ?? '',
      descripcion: _toStr(j['descripcion']),
      codigoBarra: _toStr(j['codigo_barra']) ?? '',
      precioUnitario: _toDouble(j['precio_unitario']) ?? 0.0,
      precioConDescuento: _toDouble(j['precio_con_descuento']),
      porcentajeDescuento: _toDouble(j['porcentaje_descuento']),
      categoriaNombre: _toStr(j['categoria_nombre']),
      cantidadStock: _toInt(j['cantidad_stock']) ?? 0,
      estado: _toBool(j['estado']) ?? true,
      unidadMedida: _toStr(j['unidad_medida']),
      marcaNombre: (marca is Map) ? _toStr(marca['nombre']) : null,
      imagenes: imgs
          .whereType<Map>() // asegura Map antes de parsear
          .map((e) => ProductImage.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      modelos3d: m3d
          .whereType<Map>()
          .map((e) => ProductModel3D.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  // ---------- helpers de parseo seguro ----------
  static String? _toStr(dynamic v) {
    if (v == null) return null;
    return v.toString();
  }

  static int? _toInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  static double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is num) return v.toDouble();
    if (v is String) {
      final s = v.replaceAll(',', '.').trim();
      return double.tryParse(s);
    }
    return null;
  }

  static bool? _toBool(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == 'true' || s == '1') return true;
      if (s == 'false' || s == '0') return false;
    }
    return null;
  }
}

class ProductImage {
  final int id;
  final String? url;
  final String? descripcion;
  final int orden;

  ProductImage({
    required this.id,
    this.url,
    this.descripcion,
    required this.orden,
  });

  factory ProductImage.fromJson(Map<String, dynamic> j) {
    return ProductImage(
      id: Product._toInt(j['id']) ?? 0,
      // tu serializer expone "imagen_url"
      url: Product._toStr(j['imagen_url']) ??
          Product._toStr(j['imagenUrl']) ??
          Product._toStr(j['url']),
      descripcion: Product._toStr(j['descripcion']),
      orden: Product._toInt(j['orden']) ?? 0,
    );
  }
}

class ProductModel3D {
  final int id;
  final String nombre;
  final String? glbUrl;
  final String? usdzUrl;
  final String? posterUrl;

  ProductModel3D({
    required this.id,
    required this.nombre,
    this.glbUrl,
    this.usdzUrl,
    this.posterUrl,
  });

  factory ProductModel3D.fromJson(Map<String, dynamic> j) {
    return ProductModel3D(
      id: Product._toInt(j['id']) ?? 0,
      nombre: Product._toStr(j['nombre']) ?? '',
      glbUrl: Product._toStr(j['archivo_glb_url']),
      usdzUrl: Product._toStr(j['archivo_usdz_url']),
      posterUrl: Product._toStr(j['poster_url']),
    );
  }
}
