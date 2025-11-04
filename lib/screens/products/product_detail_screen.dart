// lib/screens/products/product_detail_screen.dart
import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/product.dart';
import '../../services/ventas/cart_api.dart';
import '../../services/core/api_client.dart'; // ApiException
import 'package:sistema_creditos_app/screens/home/cart_screen.dart';
import 'product_ai_screen.dart';
// imports:
import '../../services/ventas/cart_signals.dart'; // 👈 nuevo

class ProductDetailScreen extends StatefulWidget {
  final Product product;
  const ProductDetailScreen({super.key, required this.product});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _pageCtrl = PageController();

  // Coachmark: apuntamos al botón IA
  final GlobalKey _aiBtnKey = GlobalKey();
  OverlayEntry? _coachmarkEntry;
  bool _dontShowAgain = false;

  // Estado general
  Timer? _auto;
  static const _slideInterval = Duration(seconds: 3);
  static const _slideAnimDur = Duration(milliseconds: 350);

  int _page = 0;
  int _qty = 1;
  bool _fav = false;
  bool _adding = false;

  double get _unitPrice =>
      (widget.product.porcentajeDescuento != null &&
              widget.product.porcentajeDescuento! > 0 &&
              widget.product.precioConDescuento != null)
          ? widget.product.precioConDescuento!
          : widget.product.precioUnitario;

  double get _total => _unitPrice * _qty;

  @override
void initState() {
  super.initState();
  _startAutoplayIfNeeded();
  WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowCoachmark());

  // 👇 sincroniza el contador al abrir el detalle
  CartSignals.reload();
}


  @override
  void dispose() {
    _auto?.cancel();
    _pageCtrl.dispose();
    _removeCoachmark();
    super.dispose();
  }

  // ----------------- Coachmark -----------------
  Future<void> _maybeShowCoachmark() async {
    final has3d = widget.product.modelos3d.isNotEmpty;
    final key = 'seen_3d_hint_product_${widget.product.id}';

    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getBool(key) ?? false;

    if (!seen && has3d) {
      // esperar un toque para que el botón tenga layout
      await Future.delayed(const Duration(milliseconds: 200));
      _showCoachmark(
        onClose: (dontShow) async {
          if (dontShow) await prefs.setBool(key, true);
        },
        onExplore: () async {
          await prefs.setBool(key, true);
          if (!mounted) return;
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ProductAiScreen(product: widget.product)),
          );
        },
      );
    }
  }

  void _showCoachmark({
    required ValueChanged<bool> onClose,
    required VoidCallback onExplore,
  }) {
    _removeCoachmark();

    final ctx = _aiBtnKey.currentContext;
    if (ctx == null) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;

    final iconSize = box.size;
    final iconPos = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.of(context).size;

    final cardWidth = 280.0;
    const margin = 12.0;

    final targetCenter =
        Offset(iconPos.dx + iconSize.width / 2, iconPos.dy + iconSize.height / 2);

    final showBelow = (targetCenter.dy + 180) < screen.height;
    final top = showBelow ? (targetCenter.dy + iconSize.height / 2 + margin) : null;
    final bottom = showBelow ? null : (screen.height - (iconPos.dy - margin));

    double left = targetCenter.dx - cardWidth / 2;
    left = left.clamp(margin, screen.width - cardWidth - margin);

    _coachmarkEntry = OverlayEntry(
      builder: (_) {
        return Stack(
          children: [
            // Fondo que cierra al tocar
            Positioned.fill(
              child: GestureDetector(
                onTap: () {
                  onClose(_dontShowAgain);
                  _removeCoachmark();
                },
                child: Container(color: Colors.black54),
              ),
            ),

            // Indicador pulsante apuntando al botón
            Positioned(
              left: targetCenter.dx - 18,
              top: targetCenter.dy - 18,
              child: _PulsingDot(),
            ),

            // Tarjeta informativa
            Positioned(
              left: left,
              top: top,
              bottom: bottom,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: cardWidth,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white24),
                    boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10)],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: const [
                          Icon(Icons.smart_toy_outlined, color: Colors.white),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Descubre la inmersión 3D',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Visualiza el producto en 3D y realidad aumentada.\nToca el ícono del robot para entrar.',
                        style: TextStyle(color: Colors.white70, height: 1.35),
                      ),
                      const SizedBox(height: 8),
                      StatefulBuilder(
                        builder: (context, setSB) {
                          return CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: Colors.white,
                            checkColor: Colors.black,
                            value: _dontShowAgain,
                            onChanged: (v) => setSB(() => _dontShowAgain = v ?? false),
                            title: const Text('No mostrar de nuevo',
                                style: TextStyle(color: Colors.white)),
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () {
                              onClose(_dontShowAgain);
                              _removeCoachmark();
                            },
                            child: const Text('Ahora no'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: () {
                              onClose(true);
                              _removeCoachmark();
                              onExplore();
                            },
                            icon: const Icon(Icons.view_in_ar_outlined),
                            label: const Text('Explorar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_coachmarkEntry!);
  }

  void _removeCoachmark() {
    _coachmarkEntry?.remove();
    _coachmarkEntry = null;
  }
  // ----------------- /Coachmark -----------------

  void _startAutoplayIfNeeded() {
    final imgs = widget.product.imagenes.where((e) => e.url != null).toList();
    if (imgs.length < 2) return;

    _auto?.cancel();
    _auto = Timer.periodic(_slideInterval, (_) {
      if (!mounted) return;
      final total = imgs.length;
      if (!_pageCtrl.hasClients || total < 2) return;

      final next = (_page + 1) % total;
      _pageCtrl.animateToPage(
        next,
        duration: _slideAnimDur,
        curve: Curves.easeInOut,
      );
    });
  }

  // ================= Carrito =================
  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _addToCart() async {
    final stock = widget.product.cantidadStock;

    if (stock <= 0) {
      _toast('Sin stock disponible');
      return;
    }
    if (_qty > stock) {
      _toast('Solo hay $stock unidades disponibles');
      setState(() => _qty = stock);
      return;
    }

    setState(() => _adding = true);
    try {
      await cartApi.addToCart(productId: widget.product.id, cantidad: _qty);
      await CartSignals.reload();
      final c = await cartApi.fetchCounters();
      _toast('Añadido al carrito • Items: ${c.totalItems}');
    } on ApiException catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('No se pudo añadir al carrito');
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _goToCart() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CartScreen()));
  }
  void _openImageGallery({
  required int initialIndex,
  required List<String> urls,
}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => _FullScreenImageGallery(
        urls: urls,
        initialIndex: initialIndex,
        productId: widget.product.id,
      ),
    ),
  );
}


  // ===========================================

  @override
  Widget build(BuildContext context) {
    final imgs = widget.product.imagenes.map((e) => e.url).whereType<String>().toList();
    final hasStock = widget.product.cantidadStock > 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.product.nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: const Color(0xFF0A0F1D),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          // Botón IA con key para el coachmark
          IconButton(
            key: _aiBtnKey,
            tooltip: 'Asistente IA',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ProductAiScreen(product: widget.product),
                ),
              );
            },
            icon: const Icon(Icons.smart_toy_outlined),
          ),
          // 👇 Carrito con badge reactivo
  ValueListenableBuilder<int>(
    valueListenable: CartSignals.count,
    builder: (_, qty, __) {
      final show = qty > 0;
      return Badge(
        isLabelVisible: show,
        label: show ? Text('$qty') : null,
        child: IconButton(
          tooltip: 'Carrito',
          onPressed: _goToCart,
          icon: const Icon(Icons.shopping_cart_outlined),
        ),
      );
    },
  ),
          const SizedBox(width: 4),
        ],
      ),

      // ----- BARRA FIJA INFERIOR -----
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
          decoration: const BoxDecoration(
            color: Color(0xFF0F172A),
            border: Border(top: BorderSide(color: Colors.white12)),
          ),
          child: Row(
            children: [
              // ❤️ favorito
              IconButton.filledTonal(
                onPressed: () => setState(() => _fav = !_fav),
                icon: Icon(_fav ? Icons.favorite : Icons.favorite_border),
                color: _fav ? Colors.pinkAccent : Colors.white,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withOpacity(0.06),
                  foregroundColor: Colors.white,
                ),
                tooltip: 'Favorito',
              ),
              const SizedBox(width: 10),

              // ⏬ selector cantidad (clamp por stock)
              _QtyStepper(
                value: _qty,
                onChanged: (v) {
                  final stock = widget.product.cantidadStock;
                  final bounded = stock > 0 ? (v.clamp(1, stock)) : v;
                  setState(() => _qty = bounded);
                },
              ),
              const SizedBox(width: 10),

              // CTA con total
              Expanded(
                child: FilledButton.icon(
                  onPressed: (!hasStock || _adding) ? null : _addToCart,
                  icon: _adding
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.add_shopping_cart_rounded),
                  label: Text(
                    hasStock
                        ? (_adding ? 'Añadiendo…' : 'Añadir • Bs ${_total.toStringAsFixed(2)}')
                        : 'Sin stock',
                  ),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),

      // ----- BODY -----
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(0, -1),
            end: Alignment(0, 1),
            colors: [Color(0xFF0B1220), Color(0xFF0A0F1D)],
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: [
            // ----- CARRUSEL -----
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 240,
                color: Colors.white.withOpacity(0.06),
                child: imgs.isEmpty
                    ? const Center(
                        child: Icon(Icons.image_outlined, color: Colors.white70, size: 48),
                      )
                    : Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          PageView.builder(
  controller: _pageCtrl,
  onPageChanged: (i) => setState(() => _page = i),
  itemCount: imgs.length,
  itemBuilder: (_, i) => GestureDetector(
    onTap: () {
      _openImageGallery(initialIndex: i, urls: imgs);
    },
    child: Hero(
      tag: 'product_image_${widget.product.id}_$i',
      child: Image.network(
        imgs[i],
        fit: BoxFit.cover,
        width: double.infinity,
      ),
    ),
  ),
),

                          if (imgs.length > 1)
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(
                                  imgs.length,
                                  (i) => AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    height: 8,
                                    width: (i == _page) ? 18 : 8,
                                    decoration: BoxDecoration(
                                      color: (i == _page)
                                          ? Colors.white
                                          : Colors.white.withOpacity(0.4),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 16),

            // ----- TÍTULO -----
            Text(
              widget.product.nombre,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),

            // ----- PRECIOS -----
            _PriceBlock(product: widget.product),

            const SizedBox(height: 16),

            // ----- DESCRIPCIÓN -----
            Text(
              widget.product.descripcion ?? 'Sin descripción',
              style: const TextStyle(color: Colors.white70, height: 1.35),
            ),

            const SizedBox(height: 16),

            // Info adicional
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (widget.product.categoriaNombre != null)
                  _ChipInfo(icon: Icons.category_outlined, text: widget.product.categoriaNombre!),
                if (widget.product.marcaNombre != null)
                  _ChipInfo(icon: Icons.sell_outlined, text: widget.product.marcaNombre!),
                _ChipInfo(
                  icon: Icons.inventory_2_outlined,
                  text: 'Stock: ${widget.product.cantidadStock}',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ================== Subwidgets ================== */

class _PriceBlock extends StatelessWidget {
  final Product product;
  const _PriceBlock({required this.product});

  @override
  Widget build(BuildContext context) {
    final hasDiscount =
        (product.porcentajeDescuento ?? 0) > 0 && product.precioConDescuento != null;

    return Row(
      children: [
        if (hasDiscount) ...[
          Text(
            'Bs ${product.precioConDescuento!.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'Bs ${product.precioUnitario.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white54,
              decoration: TextDecoration.lineThrough,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green.shade600,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '-${product.porcentajeDescuento!
                  .toStringAsFixed(product.porcentajeDescuento! >= 10 ? 0 : 1)}%',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
        ] else ...[
          Text(
            'Bs ${product.precioUnitario.toStringAsFixed(2)}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
        ],
      ],
    );
  }
}

class _QtyStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _QtyStepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final canDec = value > 1;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Disminuir',
            onPressed: canDec ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove),
            color: Colors.white,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '$value',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Aumentar',
            onPressed: () => onChanged(value + 1),
            icon: const Icon(Icons.add),
            color: Colors.white,
          ),
        ],
      ),
    );
  }
}
class _FullScreenImageGallery extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  final int productId;

  const _FullScreenImageGallery({
    required this.urls,
    required this.initialIndex,
    required this.productId,
  });

  @override
  State<_FullScreenImageGallery> createState() => _FullScreenImageGalleryState();
}

class _FullScreenImageGalleryState extends State<_FullScreenImageGallery> {
  late final PageController _ctrl;
  int _current = 0;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _ctrl = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          '${_current + 1} / ${widget.urls.length}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: PageView.builder(
        controller: _ctrl,
        onPageChanged: (i) => setState(() => _current = i),
        itemCount: widget.urls.length,
        itemBuilder: (_, i) {
          final url = widget.urls[i];
          return Center(
            child: InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: Hero(
                tag: 'product_image_${widget.productId}_$i',
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}


class _ChipInfo extends StatelessWidget {
  final IconData icon;
  final String text;
  const _ChipInfo({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 18, color: Colors.white),
      label: Text(text, style: const TextStyle(color: Colors.white)),
      backgroundColor: Colors.white.withOpacity(0.06),
      side: const BorderSide(color: Colors.white12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}

// Puntito pulsante para indicar el botón
class _PulsingDot extends StatefulWidget {
  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value;
        final size = lerpDouble(24, 36, t)!;
        final opacity = lerpDouble(0.9, 0.3, t)!;
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(opacity),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
  
}
