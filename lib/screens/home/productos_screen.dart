// lib/screens/products/products_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sistema_creditos_app/screens/products/product_detail_screen.dart';
import '../../services/catalog/products_api.dart';
import '../../models/product.dart';

import '../products/products_drawer.dart';
import '../products/products_search_field.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});
  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  // Filtros/UI
  String _query = '';
  int? _catId;
  int? _subId;

  // Datos/paginación
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<Product> _items = [];
  String? _nextUrl;

  // Búsqueda en vivo
  Timer? _debounce;
  bool _liveLoading = false;
  List<Product> _live = const [];
  bool get _showLive => _query.isNotEmpty && (_liveLoading || _live.isNotEmpty);

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _loadFirstPage();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _openDrawer() => _scaffoldKey.currentState?.openDrawer();

  Future<void> _loadFirstPage() async {
    setState(() {
      _loading = true;
      _error = null;
      _items = [];
      _nextUrl = null;
    });

    try {
      final page = await productsApi.list(
        page: 1,
        pageSize: _pageSize,
        q: _query.isEmpty ? null : _query,
        categoriaId: _subId == null ? _catId : null,
        subcategoriaId: _subId,
      );
      if (!mounted) return;
      setState(() {
        _items = page.results;
        _nextUrl = page.next;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _nextUrl == null) return;
    setState(() => _loadingMore = true);
    try {
      final page = await productsApi.fromAbsoluteUrl(_nextUrl!);
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...page.results];
        _nextUrl = page.next;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo cargar más: $e')),
      );
    } finally {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  // ---- Drawer callbacks ----
  void _applyDrawer(int? catId, int? subId) {
    Navigator.of(context).pop();
    setState(() {
      _catId = catId;
      _subId = subId;
    });
    _loadFirstPage();
  }

  void _clearDrawer() {
    Navigator.of(context).pop();
    setState(() {
      _catId = null;
      _subId = null;
    });
    _loadFirstPage();
  }

  // ---- Búsqueda en vivo ----
  void _onSearchChanged(String q) {
    setState(() => _query = q);
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() {
        _live = const [];
        _liveLoading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), _loadLive);
  }

  Future<void> _loadLive() async {
    setState(() {
      _liveLoading = true;
      _live = const [];
    });
    try {
      final page = await productsApi.search(
        queryText: _query,
        page: 1,
        pageSize: 6,
      );
      if (!mounted) return;
      setState(() => _live = page.results);
    } catch (_) {
      // silencioso
    } finally {
      if (!mounted) return;
      setState(() => _liveLoading = false);
    }
  }

  void _onSearchSubmit(String q) {
    setState(() {
      _query = q;
      _live = const [];
      _liveLoading = false;
    });
    _loadFirstPage();
  }

  void _dismissLive() {
    setState(() {
      _live = const [];
      _liveLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    const navBg = Color(0xFF0A0F1D);

    final content = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? _ErrorState(message: _error!, onRetry: _loadFirstPage)
            : RefreshIndicator(
                onRefresh: _loadFirstPage,
                child: (_items.isEmpty)
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(24),
                        children: const [
                          Icon(Icons.inventory_2_outlined, color: Colors.white54, size: 48),
                          SizedBox(height: 8),
                          Center(child: Text('No encontramos productos con esos filtros')),
                        ],
                      )
                    : NotificationListener<ScrollNotification>(
                        onNotification: (n) {
                          if (n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
                            _loadMore();
                          }
                          return false;
                        },
                        child: CustomScrollView(
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                              sliver: SliverGrid(
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                  childAspectRatio: 0.78,
                                ),
                                delegate: SliverChildBuilderDelegate(
                                  (context, index) {
                                    final p = _items[index];
                                    return _ProductCard(
                                      p: p,
                                      onOpen: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => ProductDetailScreen(product: p),
                                          ),
                                        );
                                      },
                                    );
                                  },
                                  childCount: _items.length,
                                ),
                              ),
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                child: _nextUrl == null
                                    ? const SizedBox.shrink()
                                    : (_loadingMore
                                        ? const Center(
                                            child: Padding(
                                              padding: EdgeInsets.all(12.0),
                                              child: CircularProgressIndicator(strokeWidth: 2),
                                            ),
                                          )
                                        : SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton.icon(
                                              onPressed: _loadMore,
                                              icon: const Icon(Icons.expand_more),
                                              label: const Text('Cargar más'),
                                            ),
                                          )),
                              ),
                            ),
                          ],
                        ),
                      ),
              );

// El body ya arranca debajo del AppBar, no sumes kToolbarHeight.
// Con 8.0 queda pegado al borde inferior del AppBar.
const overlayTop = 8.0;

    return Scaffold(
      key: _scaffoldKey,
      drawer: ProductsDrawer(
        selectedCategoryId: _catId,
        selectedSubcategoryId: _subId,
        onApply: _applyDrawer,
        onClear: _clearDrawer,
      ),
      appBar: AppBar(
        backgroundColor: navBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Filtros',
          icon: const Icon(Icons.menu),
          onPressed: _openDrawer,
        ),
        titleSpacing: 0,
        title: ProductsSearchField(
          initialText: _query,
          hintText: 'Buscar productos...',
          onChanged: _onSearchChanged, // live
          onSubmit: _onSearchSubmit,    // enter
        ),
        actions: [
          IconButton(
            tooltip: 'Limpiar búsqueda',
            icon: const Icon(Icons.clear_all_outlined),
            onPressed: () {
              setState(() {
                _query = '';
                _dismissLive();
              });
              _loadFirstPage();
            },
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(0, -1),
            end: Alignment(0, 1),
            colors: [Color(0xFF0B1220), Color(0xFF0A0F1D)],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Stack(
            children: [
              content,
              if (_showLive) ...[
                Positioned.fill(
                  child: GestureDetector(
                    onTap: _dismissLive,
                    child: Container(color: Colors.black.withOpacity(0.55)),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: overlayTop,
                  child: _LiveResultsPanel(
                    loading: _liveLoading,
                    items: _live,
                    onTapItem: (p) {
                      _dismissLive();
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p)),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/* ================== Live Results Panel ================== */

class _LiveResultsPanel extends StatelessWidget {
  final bool loading;
  final List<Product> items;
  final ValueChanged<Product> onTapItem;
  const _LiveResultsPanel({
    required this.loading,
    required this.items,
    required this.onTapItem,
  });

  @override
  Widget build(BuildContext context) {
    const cardBg = Color(0xFF0F172A);
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Card(
          color: cardBg.withOpacity(0.96),
          elevation: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: loading
                ? const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : (items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Sin resultados', style: TextStyle(color: Colors.white70)),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(color: Colors.white12, height: 1),
                        itemBuilder: (_, i) {
  final p = items[i];
  final img = p.imagenes.isNotEmpty ? p.imagenes.first.url : null;
  final hasDiscount = (p.porcentajeDescuento ?? 0) > 0;
  final priceNow = p.precioConDescuento ?? p.precioUnitario;

  return ListTile(
    onTap: () => onTapItem(p),
    leading: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 48,
        height: 48,
        color: Colors.white.withOpacity(0.06),
        child: img == null
            ? const Icon(Icons.image_outlined, color: Colors.white70)
            : Image.network(img, fit: BoxFit.cover),
      ),
    ),
    title: Row(
      children: [
        Expanded(
          child: Text(
            p.nombre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white),
          ),
        ),
        if (hasDiscount) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '-${(p.porcentajeDescuento!).toStringAsFixed(p.porcentajeDescuento! >= 10 ? 0 : 1)}%',
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ],
    ),
    subtitle: hasDiscount
        ? Row(
            children: [
              Text(
                _money(priceNow),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 8),
              Text(
                _money(p.precioUnitario),
                style: const TextStyle(
                  color: Colors.white54,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            ],
          )
        : Text(
            _money(p.precioUnitario),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
    trailing: const Icon(Icons.chevron_right, color: Colors.white54),
  );
},

                      )),
          ),
        ),
      ),
    );
  }

  static String _money(double v) => 'Bs ${v.toStringAsFixed(2)}';
}

/* ================== Card ================== */

class _ProductCard extends StatelessWidget {
  final Product p;
  final VoidCallback onOpen;
  const _ProductCard({required this.p, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    const colors = _CellARColors();
    final hasDiscount = (p.porcentajeDescuento ?? 0) > 0;
    final imgUrl = p.imagenes.isNotEmpty ? p.imagenes.first.url : null;

    return Card(
      color: colors.surface.withOpacity(0.9),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen, // único gesto: abre detalle
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Imagen
              Stack(
                children: [
                  Container(
                    height: 110,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white12),
                      image: imgUrl == null
                          ? null
                          : DecorationImage(image: NetworkImage(imgUrl), fit: BoxFit.cover),
                    ),
                    child: imgUrl == null
                        ? const Center(
                            child: Icon(Icons.image_outlined, color: Colors.white70, size: 32),
                          )
                        : null,
                  ),
                  if (hasDiscount)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade600,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '-${(p.porcentajeDescuento!).toStringAsFixed(p.porcentajeDescuento! >= 10 ? 0 : 1)}%',
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              // Nombre
              Text(
                p.nombre,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),

              const Spacer(),

              // Precio(s)
              if (hasDiscount) ...[
                Text(
                  _money(p.precioConDescuento ?? p.precioUnitario),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  _money(p.precioUnitario),
                  style: const TextStyle(
                    color: Colors.white54,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ] else ...[
                Text(
                  _money(p.precioUnitario),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _money(double v) => 'Bs ${v.toStringAsFixed(2)}';
}

/* ================== Error ================== */

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 60),
        const Icon(Icons.error_outline, size: 48, color: Colors.orangeAccent),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
        ),
        const SizedBox(height: 12),
        Center(
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ),
      ],
    );
  }
}

/* ================== Paleta ================== */

class _CellARColors {
  const _CellARColors();
  Color get primary => const Color(0xFF00C2FF);
  Color get primaryDark => const Color(0xFF0066CC);
  Color get accent => const Color(0xFFFF4D9A);
  Color get cta => const Color(0xFF00FFA3);
  Color get surface => const Color(0xFF0F172A);
}
