import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../utils/receipt_helper.dart';
import '../../main.dart';

// ─── Simple QR painter (no external dep) ─────────────────────────────────────
class _QrPainter extends CustomPainter {
  final String data;
  const _QrPainter(this.data);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black;
    final cellSize = size.width / 25;
    final rng = Random(data.hashCode);
    for (int y = 0; y < 25; y++) {
      for (int x = 0; x < 25; x++) {
        bool isFinder = (x < 7 && y < 7) || (x > 17 && y < 7) || (x < 7 && y > 17);
        bool draw = isFinder
            ? ((x == 0 || x == 6 || y == 0 || y == 6) || (x >= 2 && x <= 4 && y >= 2 && y <= 4))
            : rng.nextBool();
        if (draw) {
          canvas.drawRect(
              Rect.fromLTWH(x * cellSize, y * cellSize, cellSize, cellSize), paint);
        }
      }
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class CashierPosScreen extends StatefulWidget {
  const CashierPosScreen({super.key});
  @override
  State<CashierPosScreen> createState() => _CashierPosScreenState();
}

class _CashierPosScreenState extends State<CashierPosScreen> {
  String _selectedCategory = 'All';
  String _search = '';

  List<String> _categories(List<Product> products) {
    final cats = products.map((p) => p.category).toSet().toList()..sort();
    return ['All', ...cats];
  }

  List<Product> _filtered(List<Product> products) {
    return products.where((p) {
      final matchCat = _selectedCategory == 'All' || p.category == _selectedCategory;
      final matchSearch = p.name.toLowerCase().contains(_search.toLowerCase());
      return matchCat && matchSearch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final isWide = MediaQuery.of(context).size.width > 700;
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final categories = _categories(app.products);
    final filtered = _filtered(app.products);

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: Row(children: [
          const Icon(Icons.bakery_dining, color: Colors.white),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('RenJoy Bakery POS',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            Text('Cashier: ${app.currentUser?.displayName ?? ""}',
                style: const TextStyle(fontSize: 11)),
          ]),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Products',
            onPressed: () => context.read<AppProvider>().loadProducts(),
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: () => _confirmLogout(context),
          ),
        ],
      ),
      body: app.isLoading
          ? const Center(child: CircularProgressIndicator())
          : app.products.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.inventory_2_outlined, size: 56, color: kAccent),
                      const SizedBox(height: 12),
                      const Text('No products available.',
                          style: TextStyle(color: Colors.grey, fontSize: 14)),
                      const SizedBox(height: 8),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh'),
                        onPressed: () => context.read<AppProvider>().loadProducts(),
                      ),
                    ],
                  ),
                )
              : isWide
                  ? Row(children: [
                      Expanded(
                        flex: 3,
                        child: _ProductPanel(
                          categories: categories,
                          filtered: filtered,
                          selectedCategory: _selectedCategory,
                          search: _search,
                          onCategoryChanged: (c) => setState(() => _selectedCategory = c),
                          onSearchChanged: (s) => setState(() => _search = s),
                        ),
                      ),
                      SizedBox(width: 360, child: _CartPanel(fmt: fmt)),
                    ])
                  : _MobileLayout(
                      categories: categories,
                      filtered: filtered,
                      selectedCategory: _selectedCategory,
                      search: _search,
                      fmt: fmt,
                      onCategoryChanged: (c) => setState(() => _selectedCategory = c),
                      onSearchChanged: (s) => setState(() => _search = s),
                    ),
    );
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<AppProvider>().logout();
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

// ─── Product Panel ────────────────────────────────────────────────────────────

class _ProductPanel extends StatelessWidget {
  final List<String> categories;
  final List<Product> filtered;
  final String selectedCategory, search;
  final ValueChanged<String> onCategoryChanged, onSearchChanged;

  const _ProductPanel({
    required this.categories,
    required this.filtered,
    required this.selectedCategory,
    required this.search,
    required this.onCategoryChanged,
    required this.onSearchChanged,
  });

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppProvider>();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          onChanged: onSearchChanged,
          decoration: const InputDecoration(
            hintText: 'Search products...',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
        ),
      ),
      SizedBox(
        height: 40,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          itemCount: categories.length,
          itemBuilder: (_, i) {
            final cat = categories[i];
            final selected = cat == selectedCategory;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(cat),
                selected: selected,
                onSelected: (_) => onCategoryChanged(cat),
                selectedColor: kPrimary,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : kTextMid,
                  fontWeight: FontWeight.w500,
                  fontSize: 12,
                ),
                backgroundColor: Colors.white,
                side: BorderSide(color: selected ? kPrimary : const Color(0xFFBBDEFB)),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: filtered.isEmpty
            ? Center(
                child: Text('No products found.',
                    style: TextStyle(color: Colors.grey.shade400)))
            : GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 155,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.78,
                ),
                itemCount: filtered.length,
                itemBuilder: (_, i) => _ProductCard(
                  product: filtered[i],
                  onTap: () => app.addToCart(filtered[i]),
                ),
              ),
      ),
    ]);
  }
}

class _ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onTap;
  const _ProductCard({required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final outOfStock = product.isOutOfStock;

    return GestureDetector(
      onTap: outOfStock ? null : onTap,
      child: Opacity(
        opacity: outOfStock ? 0.5 : 1.0,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFBBDEFB), width: 1),
            boxShadow: const [
              BoxShadow(color: Color(0x121565C0), blurRadius: 8, offset: Offset(0, 3))
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                child: product.imageUrl != null && product.imageUrl!.isNotEmpty
                    ? Image.network(
                        product.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _iconPlaceholder(),
                      )
                    : _iconPlaceholder(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(product.name,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold, color: kTextDark),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(fmt.format(product.price),
                    style: const TextStyle(
                        fontSize: 13, color: kPrimary, fontWeight: FontWeight.bold)),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(
                    outOfStock ? 'Out of Stock' : 'Stock: ${product.stock}',
                    style: TextStyle(
                        fontSize: 10,
                        color: outOfStock
                            ? kError
                            : product.isLowStock
                                ? kWarning
                                : Colors.grey),
                  ),
                  if (!outOfStock)
                    Container(
                      decoration:
                          BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(6)),
                      padding: const EdgeInsets.all(2),
                      child: const Icon(Icons.add, size: 14, color: Colors.white),
                    ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _iconPlaceholder() => Container(
        color: kSurface,
        child: Center(
            child: Text(product.displayIcon, style: const TextStyle(fontSize: 36))),
      );
}

// ─── Cart Panel ───────────────────────────────────────────────────────────────

class _CartPanel extends StatelessWidget {
  final NumberFormat fmt;
  const _CartPanel({required this.fmt});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(-2, 0))],
      ),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(14),
          color: kPrimaryDark,
          child: Row(children: [
            const Icon(Icons.shopping_cart, color: Colors.white),
            const SizedBox(width: 8),
            const Text('Order',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            const Spacer(),
            if (app.cart.isNotEmpty)
              TextButton(
                onPressed: () => _confirmClear(context),
                child: const Text('Clear', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ),
          ]),
        ),
        Expanded(
          child: app.cart.isEmpty
              ? Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.shopping_cart_outlined, size: 52, color: kAccent.withAlpha(100)),
                    const SizedBox(height: 8),
                    const Text('Tap a product to add it',
                        style: TextStyle(color: Colors.grey, fontSize: 13)),
                  ]))
              : ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: app.cart.length,
                  itemBuilder: (_, i) => _CartItemRow(item: app.cart[i], fmt: fmt),
                ),
        ),
        if (app.cart.isNotEmpty) const _DiscountBar(),
        if (app.cart.isNotEmpty) _CheckoutFooter(fmt: fmt),
      ]),
    );
  }

  void _confirmClear(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Clear Order'),
        content: const Text('Remove all items from the order?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kError),
            onPressed: () {
              Navigator.pop(context);
              context.read<AppProvider>().clearCart();
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _CartItemRow extends StatelessWidget {
  final CartItem item;
  final NumberFormat fmt;
  const _CartItemRow({required this.item, required this.fmt});

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppProvider>();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      decoration: BoxDecoration(
        color: kBackground,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE3F2FD)),
      ),
      child: Row(children: [
        Container(
          width: 38, height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(8)),
          child: item.product.imageUrl != null && item.product.imageUrl!.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    item.product.imageUrl!,
                    width: 38, height: 38, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Text(item.product.displayIcon, style: const TextStyle(fontSize: 22)),
                  ),
                )
              : Text(item.product.displayIcon, style: const TextStyle(fontSize: 22)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item.product.name,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600, color: kTextDark),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(fmt.format(item.subtotal),
                style: const TextStyle(fontSize: 12, color: kPrimary)),
          ]),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          _QtyBtn(
              icon: Icons.remove,
              onPressed: () => app.updateCartQty(item.product.id, item.quantity - 1)),
          SizedBox(
            width: 32,
            child: Text('${item.quantity}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 14, color: kPrimary)),
          ),
          _QtyBtn(
              icon: Icons.add,
              onPressed: () => app.updateCartQty(item.product.id, item.quantity + 1)),
        ]),
      ]),
    );
  }
}

class _QtyBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _QtyBtn({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(6)),
          child: Icon(icon, size: 16, color: kPrimary),
        ),
      );
}

class _DiscountBar extends StatelessWidget {
  const _DiscountBar();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final ctrl = TextEditingController();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: kBackground,
      child: app.appliedDiscount != null
          ? Row(children: [
              const Icon(Icons.discount, color: Colors.green, size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${app.appliedDiscount!.code}: ${app.appliedDiscount!.percent.toStringAsFixed(0)}% OFF',
                  style: const TextStyle(
                      color: Colors.green, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ),
              TextButton(
                onPressed: () => app.removeDiscount(),
                child: const Text('Remove', style: TextStyle(color: kError, fontSize: 11)),
              ),
            ])
          : Row(children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    hintText: 'Discount code',
                    isDense: true,
                    prefixIcon: Icon(Icons.discount, size: 18, color: kPrimary),
                  ),
                  onSubmitted: (v) => _apply(context, v, ctrl),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () => _apply(context, ctrl.text, ctrl),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('Apply', style: TextStyle(fontSize: 12)),
              ),
            ]),
    );
  }

  void _apply(BuildContext context, String code, TextEditingController ctrl) {
    final ok = context.read<AppProvider>().applyDiscountCode(code);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Invalid or inactive discount code.'),
          backgroundColor: kError));
    } else {
      ctrl.clear();
    }
  }
}

class _CheckoutFooter extends StatelessWidget {
  final NumberFormat fmt;
  const _CheckoutFooter({required this.fmt});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final vatBase = app.cartTotal - app.vatAmount;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFBBDEFB), width: 1)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _TotalRow('Subtotal:', fmt.format(app.cartSubtotal)),
        if (app.discountAmount > 0)
          _TotalRow('Discount:', '- ${fmt.format(app.discountAmount)}',
              valueColor: Colors.green),
        _TotalRow('VAT Base (excl.):', fmt.format(vatBase)),
        _TotalRow('VAT 12%:', fmt.format(app.vatAmount)),
        const SizedBox(height: 4),
        const Divider(color: Color(0xFFBBDEFB)),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('TOTAL:',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: kPrimary)),
          Text(fmt.format(app.cartTotal),
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: kPrimary)),
        ]),
        const SizedBox(height: 10),
        ElevatedButton.icon(
          icon: const Icon(Icons.payment),
          label: const Text('Checkout',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          onPressed: () => showDialog(
              context: context,
              barrierDismissible: false,
              builder: (ctx) => _CheckoutDialog()),
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ]),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label, value;
  final Color? valueColor;
  const _TotalRow(this.label, this.value, {this.valueColor});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: kTextMid)),
          Text(value, style: TextStyle(fontSize: 12, color: valueColor ?? kTextDark)),
        ]),
      );
}

// ─── Checkout Dialog ──────────────────────────────────────────────────────────

class _CheckoutDialog extends StatefulWidget {
  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<_CheckoutDialog> {
  String _paymentMethod = 'Cash';
  final _cashCtrl    = TextEditingController();
  final _cardNumCtrl = TextEditingController();
  final _cardExpCtrl = TextEditingController();
  final _cardCvvCtrl = TextEditingController();
  bool _gcashConfirmed = false;
  bool _processing = false;

  @override
  void dispose() {
    _cashCtrl.dispose();
    _cardNumCtrl.dispose();
    _cardExpCtrl.dispose();
    _cardCvvCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final total = app.cartTotal;
    final paid = double.tryParse(_cashCtrl.text.replaceAll(',', '')) ?? 0;
    final change = paid - total;
    final canConfirm = _canConfirm(total, paid);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 720),
        child: Column(children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              color: kPrimary,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(children: [
              const Icon(Icons.payment, color: Colors.white, size: 26),
              const SizedBox(width: 10),
              const Text('Payment',
                  style: TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const Spacer(),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                const Text('TOTAL DUE', style: TextStyle(color: Colors.white70, fontSize: 10)),
                Text(fmt.format(total),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
              ]),
            ]),
          ),
          // Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Order summary
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: kBackground, borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    ...app.cart.map((c) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(children: [
                            Text(c.product.displayIcon,
                                style: const TextStyle(fontSize: 16)),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text('${c.product.name} x${c.quantity}',
                                    style: const TextStyle(fontSize: 12))),
                            Text(fmt.format(c.subtotal),
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.w500)),
                          ]),
                        )),
                    const Divider(color: Color(0xFFBBDEFB)),
                    if (app.discountAmount > 0)
                      _SummaryRow('Discount:',
                          '- ${fmt.format(app.discountAmount)}',
                          color: Colors.green),
                    _SummaryRow('VAT 12%:', fmt.format(app.vatAmount)),
                    _SummaryRow('TOTAL:', fmt.format(total),
                        bold: true, color: kPrimary),
                  ]),
                ),
                const SizedBox(height: 16),

                // Payment method selector
                const Text('Payment Method',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13, color: kTextDark)),
                const SizedBox(height: 8),
                Row(children: [
                  _PayBtn(
                      icon: Icons.payments_outlined,
                      label: 'Cash',
                      method: 'Cash',
                      selected: _paymentMethod,
                      onTap: (m) => setState(() {
                        _paymentMethod = m;
                        _gcashConfirmed = false;
                      })),
                  const SizedBox(width: 8),
                  _PayBtn(
                      icon: Icons.credit_card,
                      label: 'Card',
                      method: 'Card',
                      selected: _paymentMethod,
                      onTap: (m) => setState(() {
                        _paymentMethod = m;
                        _gcashConfirmed = false;
                      })),
                  const SizedBox(width: 8),
                  _PayBtn(
                      icon: Icons.qr_code,
                      label: 'GCash',
                      method: 'GCash',
                      selected: _paymentMethod,
                      onTap: (m) => setState(() {
                        _paymentMethod = m;
                        _gcashConfirmed = false;
                      })),
                ]),
                const SizedBox(height: 16),

                // ── Cash ───────────────────────────────────────────────────
                if (_paymentMethod == 'Cash') ...[
                  TextField(
                    controller: _cashCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Cash Received (₱)',
                      prefixIcon: Icon(Icons.payments_outlined, color: kPrimary),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Quick cash buttons
                  _QuickCashRow(total: total, onTap: (v) {
                    _cashCtrl.text = v.toStringAsFixed(2);
                    setState(() {});
                  }),
                  if (paid >= total && paid > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                        const Text('Change:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        Text(fmt.format(change),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: kSuccess)),
                      ]),
                    ),
                  ],
                  if (paid > 0 && paid < total)
                    Container(
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                          color: const Color(0xFFFFEBEE),
                          borderRadius: BorderRadius.circular(8)),
                      child: Text('Need ${fmt.format(total - paid)} more.',
                          style: const TextStyle(color: kError, fontSize: 12)),
                    ),
                ],

                // ── Card ───────────────────────────────────────────────────
                if (_paymentMethod == 'Card') ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: kSurface, borderRadius: BorderRadius.circular(12)),
                    child: Column(children: [
                      const Icon(Icons.credit_card, color: kPrimary, size: 32),
                      const SizedBox(height: 4),
                      Text('Amount to charge: ${fmt.format(total)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, color: kPrimary)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _cardNumCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      _CardNumberFormatter()
                    ],
                    maxLength: 19,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Card Number',
                      prefixIcon: Icon(Icons.credit_card, color: kPrimary),
                      hintText: 'XXXX  XXXX  XXXX  XXXX',
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _cardExpCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          _ExpiryFormatter()
                        ],
                        maxLength: 5,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                            labelText: 'Expiry', hintText: 'MM/YY'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _cardCvvCtrl,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 4,
                        onChanged: (_) => setState(() {}),
                        decoration:
                            const InputDecoration(labelText: 'CVV', hintText: '•••'),
                      ),
                    ),
                  ]),
                  if (_cardNumCtrl.text.replaceAll(' ', '').length == 16 &&
                      _cardExpCtrl.text.length == 5 &&
                      _cardCvvCtrl.text.length >= 3)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: const Color(0xFFE8F5E9),
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        const Icon(Icons.check_circle, color: Colors.green, size: 18),
                        const SizedBox(width: 8),
                        Text('Card details entered — ${fmt.format(total)} ready to charge',
                            style: const TextStyle(color: Colors.green, fontSize: 12)),
                      ]),
                    ),
                ],

                // ── GCash / QR ─────────────────────────────────────────────
                if (_paymentMethod == 'GCash') ...[
                  Center(
                    child: Column(children: [
                      const Text('Scan QR Code to Pay',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: kPrimary)),
                      const SizedBox(height: 4),
                      Text(fmt.format(total),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: kPrimary)),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: const Color(0xFFBBDEFB), width: 2),
                        ),
                        child: SizedBox(
                          width: 180, height: 180,
                          child: CustomPaint(
                              painter: _QrPainter('GCASH:${total.toStringAsFixed(2)}')),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                            color: kSurface,
                            borderRadius: BorderRadius.circular(20)),
                        child: const Text('GCash / GrabPay / Maya',
                            style: TextStyle(
                                color: kPrimary, fontWeight: FontWeight.w500)),
                      ),
                      const SizedBox(height: 14),
                      // Confirm received button
                      if (!_gcashConfirmed)
                        ElevatedButton.icon(
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Payment Received'),
                          onPressed: () => setState(() => _gcashConfirmed = true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.check_circle, color: Colors.green),
                            const SizedBox(width: 8),
                            Text('Payment of ${fmt.format(total)} confirmed!',
                                style: const TextStyle(
                                    color: Colors.green, fontWeight: FontWeight.bold)),
                          ]),
                        ),
                    ]),
                  ),
                ],
              ]),
            ),
          ),
          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _processing ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: kPrimary),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text('Cancel', style: TextStyle(color: kPrimary)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  icon: _processing
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.check_circle),
                  label: const Text('Confirm & Receipt',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: (canConfirm && !_processing)
                      ? () => _doCheckout(context)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  bool _canConfirm(double total, double paid) {
    switch (_paymentMethod) {
      case 'Cash':
        return paid >= total && paid > 0;
      case 'Card':
        final num = _cardNumCtrl.text.replaceAll(' ', '');
        return num.length == 16 &&
            _cardExpCtrl.text.length == 5 &&
            _cardCvvCtrl.text.length >= 3;
      case 'GCash':
        return _gcashConfirmed;
      default:
        return true;
    }
  }

  Future<void> _doCheckout(BuildContext context) async {
    setState(() => _processing = true);
    final app = context.read<AppProvider>();
    final total = app.cartTotal;
    final paid = _paymentMethod == 'Cash'
        ? (double.tryParse(_cashCtrl.text.replaceAll(',', '')) ?? total)
        : total;
    final cardLast4 = _paymentMethod == 'Card' &&
            _cardNumCtrl.text.replaceAll(' ', '').length >= 16
        ? _cardNumCtrl.text.replaceAll(' ', '').substring(12)
        : null;

    BakeryTransaction? tx;
    String? checkoutError;

    // Run checkout BEFORE closing the dialog so context stays valid
    try {
      tx = await app.checkout(
        amountPaid: paid,
        paymentMethod: _paymentMethod,
        cardLast4: cardLast4,
      );
    } catch (e) {
      checkoutError = e.toString();
    }

    if (!mounted) return;
  
    final rootContext = Navigator.of(context).context;

    // Close the checkout dialog
    Navigator.of(context).pop();

    if (checkoutError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Checkout failed: $checkoutError'),
          backgroundColor: kError,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Refresh transactions in background
    app.loadAllTransactions(filter: 'today');

    // Show receipt — use a short delay so the dialog stack is clear
    if (tx != null && context.mounted) {
      if (context.mounted) showReceiptDialog(context, tx);
    }
  }
}

// ─── Quick cash row ───────────────────────────────────────────────────────────

class _QuickCashRow extends StatelessWidget {
  final double total;
  final ValueChanged<double> onTap;
  const _QuickCashRow({required this.total, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Round up to the nearest convenient denominations
    final suggestions = <double>{
      total,
      (total / 20).ceil() * 20.0,
      (total / 50).ceil() * 50.0,
      (total / 100).ceil() * 100.0,
      500.0,
      1000.0,
    }.where((v) => v >= total).toList()..sort();

    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 0);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: suggestions.take(5).map((v) {
          return Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 4),
            child: OutlinedButton(
              onPressed: () => onTap(v),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: kPrimary),
                foregroundColor: kPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: const Size(0, 0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(fmt.format(v), style: const TextStyle(fontSize: 12)),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Pay button ───────────────────────────────────────────────────────────────

class _PayBtn extends StatelessWidget {
  final IconData icon;
  final String label, method, selected;
  final ValueChanged<String> onTap;
  const _PayBtn({
    required this.icon,
    required this.label,
    required this.method,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sel = method == selected;
    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(method),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? kPrimary : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? kPrimary : const Color(0xFFBBDEFB)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: sel ? Colors.white : kTextMid, size: 18),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    color: sel ? Colors.white : kTextMid,
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label, value;
  final bool bold;
  final Color? color;
  const _SummaryRow(this.label, this.value, {this.bold = false, this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  color: color)),
          Text(value,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                  color: color)),
        ]),
      );
}

// ─── Text formatters ──────────────────────────────────────────────────────────

class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue val) {
    final digits = val.text.replaceAll(' ', '');
    final buf = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write('  ');
      buf.write(digits[i]);
    }
    final s = buf.toString();
    return val.copyWith(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue val) {
    final digits = val.text.replaceAll('/', '');
    String s = digits;
    if (digits.length >= 2) {
      s = '${digits.substring(0, 2)}/${digits.substring(2)}';
    }
    return val.copyWith(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}

// ─── Mobile layout ────────────────────────────────────────────────────────────

class _MobileLayout extends StatefulWidget {
  final List<String> categories;
  final List<Product> filtered;
  final String selectedCategory, search;
  final NumberFormat fmt;
  final ValueChanged<String> onCategoryChanged, onSearchChanged;

  const _MobileLayout({
    required this.categories,
    required this.filtered,
    required this.selectedCategory,
    required this.search,
    required this.fmt,
    required this.onCategoryChanged,
    required this.onSearchChanged,
  });

  @override
  State<_MobileLayout> createState() => _MobileLayoutState();
}

class _MobileLayoutState extends State<_MobileLayout> {
  bool _showCart = false;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    return Stack(children: [
      Column(children: [
        Expanded(
          child: _ProductPanel(
            categories: widget.categories,
            filtered: widget.filtered,
            selectedCategory: widget.selectedCategory,
            search: widget.search,
            onCategoryChanged: widget.onCategoryChanged,
            onSearchChanged: widget.onSearchChanged,
          ),
        ),
      ]),
      if (!_showCart)
        Positioned(
          bottom: 20, right: 20,
          child: FloatingActionButton.extended(
            onPressed: () => setState(() => _showCart = true),
            backgroundColor: kPrimary,
            icon: Stack(children: [
              const Icon(Icons.shopping_cart, color: Colors.white),
              if (app.cart.isNotEmpty)
                Positioned(
                  right: 0, top: 0,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(color: kError, shape: BoxShape.circle),
                    child: Text('${app.cart.length}',
                        style: const TextStyle(color: Colors.white, fontSize: 8)),
                  ),
                ),
            ]),
            label: Text(
              '${app.cart.length} · ${widget.fmt.format(app.cartTotal)}',
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
      if (_showCart)
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => _showCart = false),
            child: Container(color: Colors.black38),
          ),
        ),
      if (_showCart)
        Positioned(
          right: 0, top: 0, bottom: 0,
          width: MediaQuery.of(context).size.width * 0.88,
          child: Material(
              elevation: 16, child: _CartPanel(fmt: widget.fmt)),
        ),
    ]);
  }
}
