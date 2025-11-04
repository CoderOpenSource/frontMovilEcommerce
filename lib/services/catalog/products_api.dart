import 'package:flutter/foundation.dart';
import '../core/api_client.dart';
import '../../models/product.dart';
import '../../models/paginated.dart';

class ProductsApi {
  const ProductsApi();

  /// Construye el mapa de query params estándar (DRF)
  Map<String, String> _baseQuery({
    int page = 1,
    int pageSize = 20,
    String? q,
    int? categoriaId,
    int? subcategoriaId,
    String? sinStock, // null | '0' | '1' | 'all'
  }) {
    final m = <String, String>{
      'page': '$page',
      'page_size': '$pageSize',
    };
    if (q != null && q.trim().isNotEmpty) m['q'] = q.trim();
    if (categoriaId != null) m['categoria'] = '$categoriaId';
    if (subcategoriaId != null) m['subcategoria'] = '$subcategoriaId';
    if (sinStock != null) m['sin_stock'] = sinStock;
    return m;
  }

  /// GET /productos/  (lista con filtros/búsqueda/paginación)
  Future<Paginated<Product>> list({
    int page = 1,
    int pageSize = 20,
    String? q,
    int? categoriaId,
    int? subcategoriaId,
    String? sinStock, // '0' (default backend), '1' (solo sin stock), 'all'
  }) async {
    final query = _baseQuery(
      page: page,
      pageSize: pageSize,
      q: q,
      categoriaId: categoriaId,
      subcategoriaId: subcategoriaId,
      sinStock: sinStock,
    );

    final data = await api.get('/productos/', query: query);
    // data: { count, next, previous, results: [...] }
    final results = (data['results'] as List?) ?? const [];
    return Paginated<Product>(
      count: data['count'] ?? results.length,
      next: data['next'],
      previous: data['previous'],
      results: results.map((e) => Product.fromJson(e)).toList().cast<Product>(),
    );
  }

  /// Atajos
  Future<Paginated<Product>> byCategoria({
    required int categoriaId,
    int page = 1,
    int pageSize = 20,
    String? sinStock,
  }) =>
      list(page: page, pageSize: pageSize, categoriaId: categoriaId, sinStock: sinStock);

  Future<Paginated<Product>> bySubcategoria({
    required int subcategoriaId,
    int page = 1,
    int pageSize = 20,
    String? sinStock,
  }) =>
      list(page: page, pageSize: pageSize, subcategoriaId: subcategoriaId, sinStock: sinStock);

  Future<Paginated<Product>> search({
    required String queryText,
    int page = 1,
    int pageSize = 20,
    String? sinStock,
  }) =>
      list(page: page, pageSize: pageSize, q: queryText, sinStock: sinStock);

  /// GET /productos/{id}/
  Future<Product> retrieve(int id) async {
    final data = await api.get('/productos/$id/');
    return Product.fromJson(data);
  }

  /// GET /productos/{id}/similares/
  Future<List<Product>> similares(int id) async {
    final data = await api.get('/productos/$id/similares/');
    final list = (data as List?) ?? const [];
    return list.map((e) => Product.fromJson(e)).toList().cast<Product>();
  }

  /// Helpers para seguir "next/previous" URLs de DRF (si las usas directamente)
  Future<Paginated<Product>> fromAbsoluteUrl(String url) async {
    // Como tu ApiClient construye URLs a partir de path, cuando pases absolute,
    // puedes agregar un método GET absoluto si quieres. Alternativa: parsear querys.
    // Aquí una opción simple: extrae solo la parte de query y re-llama list().
    final uri = Uri.parse(url);
    final params = Map<String, String>.from(uri.queryParameters);

    // Normaliza params conocidos
    final page = int.tryParse(params['page'] ?? '1') ?? 1;
    final pageSize = int.tryParse(params['page_size'] ?? '20') ?? 20;
    final q = params['q'];
    final categoriaId = int.tryParse(params['categoria'] ?? '');
    final subcategoriaId = int.tryParse(params['subcategoria'] ?? '');
    final sinStock = params['sin_stock'];

    return list(
      page: page,
      pageSize: pageSize,
      q: q,
      categoriaId: categoriaId,
      subcategoriaId: subcategoriaId,
      sinStock: sinStock,
    );
  }
}

const productsApi = ProductsApi();
