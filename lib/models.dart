// lib/models.dart — Sweet Crumbs Bakery POS v2 (Blue Palette)

class BakeryUser {
  final String id;
  final String email;
  final String role; // 'owner' | 'manager' | 'cashier'
  final String fullName;
  final bool isActive;
  final String? pin;

  const BakeryUser({
    required this.id,
    required this.email,
    required this.role,
    required this.fullName,
    this.isActive = true,
    this.pin,
  });

  bool get isOwner => role == 'owner';
  bool get isManager => role == 'manager';
  bool get isCashier => role == 'cashier';
  bool get isOwnerOrManager => isOwner || isManager;

  String get displayName =>
      fullName.trim().isNotEmpty ? fullName.trim() : email.split('@').first;

  String get roleLabel {
    switch (role) {
      case 'owner':   return 'Owner';
      case 'manager': return 'Manager';
      default:        return 'Cashier';
    }
  }

  factory BakeryUser.fromProfileJson(Map<String, dynamic> j) => BakeryUser(
        id:       j['id'] as String,
        email:    j['email'] as String? ?? '',
        role:     j['role'] as String? ?? 'cashier',
        fullName: j['full_name'] as String? ?? '',
        isActive: j['is_active'] as bool? ?? true,
        pin:      j['pin'] as String?,
      );
}

// ─── Product ──────────────────────────────────────────────────────────────────

class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double cost;
  int stock; // mutable so cart can clamp against it
  final String unit;
  final bool isActive;
  final String? imageUrl;
  final String? iconEmoji;

  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.cost,
    required this.stock,
    this.unit = 'pcs',
    this.isActive = true,
    this.imageUrl,
    this.iconEmoji,
  });

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id:       j['id'].toString(),
        name:     j['name'] as String? ?? '',
        category: j['category'] as String? ?? 'General',
        price:    (j['price'] as num?)?.toDouble() ?? 0.0,
        cost:     (j['cost'] as num?)?.toDouble() ?? 0.0,
        stock:    (j['stock'] as num?)?.toInt() ?? 0,
        unit:     j['unit'] as String? ?? 'pcs',
        isActive: j['is_active'] as bool? ?? true,
        imageUrl: j['image_url'] as String?,
        iconEmoji: j['icon_emoji'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name':       name,
        'category':   category,
        'price':      price,
        'cost':       cost,
        'stock':      stock,
        'unit':       unit,
        'image_url':  imageUrl,
        'icon_emoji': iconEmoji,
        'is_active':  isActive,
      };

  bool get isOutOfStock => stock <= 0;
  bool get isLowStock   => stock > 0 && stock <= 10;
  String get displayIcon => iconEmoji?.isNotEmpty == true ? iconEmoji! : '🍞';

  Product copyWith({int? stock, String? iconEmoji}) => Product(
        id: id, name: name, category: category,
        price: price, cost: cost,
        stock: stock ?? this.stock,
        unit: unit, isActive: isActive,
        imageUrl: imageUrl,
        iconEmoji: iconEmoji ?? this.iconEmoji,
      );
}

// ─── Cart ─────────────────────────────────────────────────────────────────────

class CartItem {
  final Product product;
  int quantity;
  CartItem({required this.product, this.quantity = 1});
  double get subtotal => product.price * quantity;
}

// ─── Transaction ──────────────────────────────────────────────────────────────

class TransactionItem {
  final String id;
  final String transactionId;
  final String productId;
  final String productName;
  final double unitPrice;
  final int quantity;
  final double subtotal;

  const TransactionItem({
    required this.id, required this.transactionId, required this.productId,
    required this.productName, required this.unitPrice,
    required this.quantity, required this.subtotal,
  });

  factory TransactionItem.fromJson(Map<String, dynamic> j) => TransactionItem(
        id:            j['id'] as String,
        transactionId: j['transaction_id'] as String,
        productId:     j['product_id'] as String,
        productName:   j['product_name'] as String,
        unitPrice:     (j['unit_price'] as num).toDouble(),
        quantity:      (j['quantity'] as num).toInt(),
        subtotal:      (j['subtotal'] as num).toDouble(),
      );
}

class BakeryTransaction {
  final String id;
  final List<TransactionItem> items;
  final double subtotalAmount;
  final double discountAmount;
  final double totalAmount;
  final double vatAmount;
  final double amountPaid;
  final double changeAmount;
  final String paymentMethod;
  final String cashierName;
  final DateTime transactedAt;
  final String? discountCode;
  final String? cardLast4;

  const BakeryTransaction({
    required this.id, required this.items,
    required this.subtotalAmount, required this.discountAmount,
    required this.totalAmount, required this.vatAmount,
    required this.amountPaid, required this.changeAmount,
    required this.paymentMethod, required this.cashierName,
    required this.transactedAt, this.discountCode, this.cardLast4,
  });

  factory BakeryTransaction.fromJson(
      Map<String, dynamic> j, List<TransactionItem> items) {
    final total    = (j['total_amount'] as num).toDouble();
    final discount = (j['discount_amount'] as num?)?.toDouble() ?? 0.0;
    final subtotal = total + discount;
    final vat      = total - (total / 1.12);
    return BakeryTransaction(
      id: j['id'] as String, items: items,
      subtotalAmount: subtotal, discountAmount: discount,
      totalAmount: total, vatAmount: vat,
      amountPaid:    (j['amount_paid'] as num).toDouble(),
      changeAmount:  (j['change_amount'] as num).toDouble(),
      paymentMethod: j['payment_method'] as String,
      cashierName:   j['cashier_name'] as String,
      transactedAt:  DateTime.parse(j['transacted_at'] as String).toLocal(),
      discountCode:  j['discount_code'] as String?,
      cardLast4:     j['card_last4'] as String?,
    );
  }
}

// ─── Dashboard ────────────────────────────────────────────────────────────────

class DashboardStats {
  final double salesToday;
  final int transactionsToday;
  final int producedToday;
  final int wasteToday;
  final int lowStockCount;

  const DashboardStats({
    this.salesToday = 0.0, this.transactionsToday = 0,
    this.producedToday = 0, this.wasteToday = 0, this.lowStockCount = 0,
  });

  factory DashboardStats.fromJson(Map<String, dynamic> j) => DashboardStats(
        salesToday:        (j['sales_today'] as num?)?.toDouble() ?? 0.0,
        transactionsToday: (j['transactions_today'] as num?)?.toInt() ?? 0,
        producedToday:     (j['produced_today'] as num?)?.toInt() ?? 0,
        wasteToday:        (j['waste_today'] as num?)?.toInt() ?? 0,
        lowStockCount:     (j['low_stock_count'] as num?)?.toInt() ?? 0,
      );
}

// ─── Production ───────────────────────────────────────────────────────────────

class ProductionBatch {
  final String id;
  final String productId;
  final String productName;
  final int quantityProduced;
  final int quantityWaste;
  final double productionCost;
  final DateTime producedAt;
  final String recordedBy;

  const ProductionBatch({
    required this.id, required this.productId, required this.productName,
    required this.quantityProduced, required this.quantityWaste,
    required this.productionCost, required this.producedAt, required this.recordedBy,
  });

  int get netProduced => quantityProduced - quantityWaste;

  factory ProductionBatch.fromJson(Map<String, dynamic> j) => ProductionBatch(
        id:               j['id'] as String,
        productId:        j['product_id'] as String,
        productName:      j['product_name'] as String,
        quantityProduced: (j['quantity_produced'] as num).toInt(),
        quantityWaste:    (j['quantity_waste'] as num?)?.toInt() ?? 0,
        productionCost:   (j['production_cost'] as num?)?.toDouble() ?? 0.0,
        producedAt:       DateTime.parse(j['produced_at'] as String).toLocal(),
        recordedBy:       j['recorded_by'] as String? ?? '',
      );
}

// ─── Discount ─────────────────────────────────────────────────────────────────

class DiscountCode {
  final String code;
  final double percent;
  final bool isActive;
  const DiscountCode({
    required this.code,
    required this.percent,
    this.isActive = true,
  });
}