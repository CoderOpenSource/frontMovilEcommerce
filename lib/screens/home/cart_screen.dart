import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'; // kDebugMode, debugPrint
import 'package:sistema_creditos_app/models/product.dart';
import 'package:sistema_creditos_app/screens/home/checkout_screen.dart';
import 'package:sistema_creditos_app/screens/products/product_detail_screen.dart';
import 'package:sistema_creditos_app/widgets/recommendations/apriori_or_similar_strip.dart';
import '../../widgets/recommendations/similar_products_strip.dart';

// API del carrito y manejo de errores
import '../../services/ventas/cart_api.dart';
import '../../services/core/api_client.dart'; // ApiException

// Sheet para aplicar cupones (sin rutas)
import 'apply_coupon_sheet.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});
  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  bool _loading = true;
  Cart? _cart;
  List<CartItem> _items = [];

  /// busy por ítem (mientras actualizas cantidad o eliminas)
  final Set<int> _busyItems = {};

  void setStateSafe(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _loadCart();
  }

  // ===== DEBUG =====
  void _dumpCart(Cart? cart) {
    if (!kDebugMode) return;
    if (cart == null) {
      debugPrint('[CART] cart=null');
      return;
    }
    debugPrint('[CART] id=${cart.id} usuario=${cart.usuario} estado=${cart.estado} '
        'totalEstimado=${cart.totalEstimado} descAplicado=${cart.descuentoAplicado} '
        'cuponId=${cart.cuponId} fechaActualizacion=${cart.fechaActualizacion}');
    debugPrint('[CART] items.len=${cart.items.length}');
    for (final it in cart.items) {
      final u = _unitPriceForProduct(it.product);
      debugPrint('  - itemId=${it.id} prodId=${it.product.id} '
          'nombre="${it.product.nombre}" qty=${it.cantidad} unit=$u line=${u * it.cantidad}');
    }
  }

  // ====== Carga ======
  Future<void> _loadCart() async {
    if (kDebugMode) debugPrint('[_loadCart] start');
    setStateSafe(() => _loading = true);

    try {
      final cart = await cartApi.fetchActiveCart(); // null si no hay carrito
      setStateSafe(() {
        _cart = cart;
        _items = cart?.items ?? <CartItem>[];
      });
      _dumpCart(cart);
    } on ApiException catch (e, st) {
      if (kDebugMode) {
        debugPrint('[_loadCart][ApiException] status=${e.status} message="${e.message}" data=${e.data}');
        debugPrint('[_loadCart][ApiException] stack:\n$st');
      }
      _toast(e.message);
      setStateSafe(() {
        _cart = null;
        _items = <CartItem>[];
      });
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[_loadCart][UNKNOWN] $e');
        debugPrint('[_loadCart][UNKNOWN] stack:\n$st');
      }
      _toast('No se pudo cargar el carrito');
      setStateSafe(() {
        _cart = null;
        _items = <CartItem>[];
      });
    } finally {
      setStateSafe(() => _loading = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // --------- Reglas de precios (DESCUENTOS) ---------
  bool _hasDiscount(Product p) =>
      (p.porcentajeDescuento ?? 0) > 0 && (p.precioConDescuento != null);

  double _unitPriceForProduct(Product p) =>
      _hasDiscount(p) ? p.precioConDescuento! : p.precioUnitario;

  double _lineTotal(CartItem it) => _unitPriceForProduct(it.product) * it.cantidad;

  // Subtotal calculado SIEMPRE desde los items locales (precio con descuento si aplica)
  double get _subtotal {
    double acc = 0;
    for (final it in _items) {
      acc += _lineTotal(it);
    }
    return acc;
  }

  // 👇 Descuento que informa el backend en el carrito (por cupón)
  double get _couponDiscount => _cart?.descuentoAplicado ?? 0.0;

  // ✅ Considera cupón asignado aunque el descuento sea 0 (shipping, etc.)
  bool get _couponAssigned => _cart?.cuponId != null;

  // Total final mostrado
  double get _total => (_subtotal - _couponDiscount).clamp(0, 999999999).toDouble();

  String _fmt(double v) => 'Bs ${v.toStringAsFixed(2)}';

  // --------- Operaciones por ítem ---------
  bool _isBusy(int itemId) => _busyItems.contains(itemId);
  void _setBusy(int itemId, bool v) {
    setStateSafe(() {
      if (v) {
        _busyItems.add(itemId);
      } else {
        _busyItems.remove(itemId);
      }
    });
  }

  Future<void> _incQty(int index) async {
    final it = _items[index];
    final newQty = it.cantidad + 1;

    final stock = it.product.cantidadStock ?? 0;
    if (stock > 0 && newQty > stock) {
      _toast('Solo hay $stock unidades disponibles');
      return;
    }

    _setBusy(it.id, true);
    try {
      await cartApi.updateItemQuantity(itemId: it.id, cantidad: newQty);
      await _loadCart();
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('No se pudo actualizar la cantidad');
    } finally {
      if (mounted) _setBusy(it.id, false);
    }
  }

  Future<void> _decQty(int index) async {
    final it = _items[index];
    if (it.cantidad <= 1) return;
    _setBusy(it.id, true);
    try {
      await cartApi.updateItemQuantity(itemId: it.id, cantidad: it.cantidad - 1);
      await _loadCart();
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('No se pudo actualizar la cantidad');
    } finally {
      if (mounted) _setBusy(it.id, false);
    }
  }

  Future<void> _remove(int index) async {
    final it = _items[index];
    _setBusy(it.id, true);
    try {
      await cartApi.removeItem(itemId: it.id);
      await _loadCart();
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('No se pudo eliminar el producto');
    } finally {
      if (mounted) _setBusy(it.id, false);
    }
  }

  // —— Cupón: abrir sheet y remover ——
  Future<void> _openApplyCoupon() async {
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const ApplyCouponSheet(),
    );
    if (applied == true) {
      await _loadCart(); // refresca para ver descuento_aplicado / cuponId
    }
  }

  Future<void> _removeCoupon() async {
    try {
      await cartApi.removeCoupon();
      if (!mounted) return;
      _toast('Cupón removido');
      await _loadCart();
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('No se pudo remover el cupón');
    }
  }

  String? _thumbUrl(CartItem it) {
    final imgs = it.product.imagenes.map((e) => e.url).whereType<String>().toList();
    return imgs.isNotEmpty ? imgs.first : null;
  }

  @override
  Widget build(BuildContext context) {
    const colors = _CellARColors();
    final hasItems = _items.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Carrito'),
        backgroundColor: const Color(0xFF0A0F1D),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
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
          child: RefreshIndicator(
            onRefresh: _loadCart,
            child: _loading
                ? const Center(
                    child: SizedBox(
                      height: 26, width: 26,
                      child: CircularProgressIndicator(strokeWidth: 2.6),
                    ),
                  )
                : hasItems
    ? ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 160),
        // 👇 +1 para el “footer” de recomendaciones
        itemCount: _items.length + 1,
        separatorBuilder: (_, i) {
          // no dibujar separador después del último item de productos
          return (i < _items.length - 1)
              ? const Divider(color: Colors.white12)
              : const SizedBox.shrink();
        },
        itemBuilder: (ctx, i) {
          // ---------- Footer de recomendaciones similares ----------
          // ---------- Footer de recomendaciones (Apriori -> fallback Similares) ----------
if (i == _items.length) {
  if (_items.isEmpty) return const SizedBox.shrink();

  final exclude = _items.map((e) => e.product.id).toSet();
  final seedNames = _items
      .map((e) => e.product.nombre.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final baseId = _items.last.product.id; // para fallback similares

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 18),
      AprioriOrSimilarStrip(
        title: 'Los usuarios también compraron',
        seedProductNames: seedNames,     // Apriori por NOMBRES
        fallbackProductoId: baseId,      // si apriori viene vacío
        excludeIds: exclude,             // no recomendar lo ya agregado
        maxItems: 10,
        onTap: (p) {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ProductDetailScreen(product: p)),
          );
        },
      ),
    ],
  );
}


          // ---------- Item de carrito normal ----------
          final it = _items[i];
          final p = it.product;
          final busy = _isBusy(it.id);
          final thumb = _thumbUrl(it);
          final hasDisc = _hasDiscount(p);
          final unit = _unitPriceForProduct(p);
          final line = _lineTotal(it);

          return Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // thumb
                  Container(
                    height: 60, width: 60,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: thumb == null
                        ? const Icon(Icons.image_outlined, color: Colors.white70)
                        : Image.network(thumb, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 12),

                  // nombre + precios + qty
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Nombre + badge descuento
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                p.nombre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (hasDisc)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade600,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '-${(p.porcentajeDescuento!).toStringAsFixed(p.porcentajeDescuento! >= 10 ? 0 : 1)}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),

                        // Precios
                        Row(
                          children: [
                            Text(
                              _fmt(unit),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (hasDisc) ...[
                              const SizedBox(width: 8),
                              Text(
                                _fmt(p.precioUnitario),
                                style: const TextStyle(
                                  color: Colors.white54,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),

                        // Cantidad + total de línea
                        Row(
                          children: [
                            IconButton(
                              onPressed: busy ? null : () => _decQty(i),
                              icon: const Icon(Icons.remove_circle_outline, color: Colors.white70),
                              tooltip: 'Disminuir',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                '${it.cantidad}',
                                style: const TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.w800),
                              ),
                            ),
                            IconButton(
                              onPressed: busy ? null : () => _incQty(i),
                              icon: const Icon(Icons.add_circle_outline, color: Colors.white70),
                              tooltip: 'Aumentar',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                            const Spacer(),
                            Text(
                              _fmt(line),
                              style: const TextStyle(
                                color: Colors.white70, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // eliminar
                  IconButton(
                    onPressed: busy ? null : () => _remove(i),
                    icon: const Icon(Icons.delete_outline, color: Color(0xFFFF6B6B)),
                    tooltip: 'Eliminar',
                  ),
                ],
              ),

              if (busy)
                Positioned.fill(
                  child: Container(
                    color: Colors.black.withOpacity(0.25),
                    alignment: Alignment.center,
                    child: const SizedBox(
                      height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
            ],
          );
        },
      )
    : ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 160),
        children: const [ _EmptyState() ],
      ),

          ),
        ),
      ),

      // ====== Bottom fijo con cupón + totales + CTA ======
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Subtotal
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Subtotal',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    _fmt(_subtotal),
                    style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ],
              ),

              // Línea “Cupón aplicado” (aunque el descuento sea 0)
              if (_couponAssigned) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Text('Cupón', style: TextStyle(color: Colors.white70)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.purple.shade600,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'APLICADO',
                            style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    // si hay descuento distinto de 0, muestro el monto
                    if (_couponDiscount > 0)
                      Text(
                        '- ${_fmt(_couponDiscount)}',
                        style: const TextStyle(color: Colors.greenAccent, fontWeight: FontWeight.w800),
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 10),

              // Acciones de cupón (Aplicar deshabilitado si no hay ítems)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _items.isEmpty ? null : _openApplyCoupon,
                      icon: const Icon(Icons.card_giftcard_outlined),
                      label: const Text('Aplicar cupón'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white24),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  if (_couponAssigned) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _removeCoupon,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Quitar cupón'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF6B6B),   // rojo “danger”
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 10),

              // Total final
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Total',
                      style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                  Text(
                    _fmt(_total),
                    style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: (!_loading && _items.isNotEmpty)
                      ? () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const CheckoutScreen()),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.lock_outline_rounded),
                  label: const Text('Ir a pagar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.cta,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ======= Widgets simples ======= */

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFF0F172A).withOpacity(0.9),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: const Padding(
        padding: EdgeInsets.all(18),
        child: Column(
          children: [
            Icon(Icons.shopping_cart_outlined, color: Colors.white54, size: 42),
            SizedBox(height: 8),
            Text('Tu carrito está vacío', style: TextStyle(color: Colors.white)),
            SizedBox(height: 4),
            Text('Explora productos y agrégalos al carrito.',
                style: TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

/* ======= Theme ======= */
class _CellARColors {
  const _CellARColors();
  Color get primary => const Color(0xFF00C2FF);
  Color get primaryDark => const Color(0xFF0066CC);
  Color get accent => const Color(0xFFFF4D9A);
  Color get cta => const Color(0xFF00FFA3); // CTA verde-menta
  Color get surface => const Color(0xFF0F172A);
}
