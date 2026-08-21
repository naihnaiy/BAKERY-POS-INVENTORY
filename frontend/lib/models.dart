

import 'dart:convert';

class BakeryUser {
  final String id;
  final String email;
  final String role; 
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

class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final double cost;
  int stock; 
  final String unit;
  final String? sku;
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
    this.sku,
    this.isActive = true,
    this.imageUrl,
    this.iconEmoji,
    this.lowStockThreshold,
  });

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id:       j['id'].toString(),
        name:     j['name'] as String? ?? '',
        category: j['category'] as String? ?? 'General',
        price:    (j['price'] as num?)?.toDouble() ?? 0.0,
        cost:     (j['cost'] as num?)?.toDouble() ?? 0.0,
        stock:    (j['stock'] as num?)?.toInt() ?? 0,
        unit:     j['unit'] as String? ?? 'pcs',
        sku: j['sku'] as String?,
        isActive: j['is_active'] as bool? ?? true,
        imageUrl: j['image_url'] as String?,
        iconEmoji: j['icon_emoji'] as String?,
        lowStockThreshold: (j['low_stock_threshold'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'name':       name,
        'category':   category,
        'price':      price,
        'cost':       cost,
        'stock':      stock,
        'unit':       unit,
        'sku': sku,
        'image_url':  imageUrl,
        'icon_emoji': iconEmoji,
        'is_active':  isActive,
      };

  bool get isOutOfStock => stock <= 0;
  int? lowStockThreshold;
  bool get isLowStock => stock > 0 && stock <= (lowStockThreshold ?? 10);
  String get displayIcon => iconEmoji?.isNotEmpty == true ? iconEmoji! : '🍞';

  Product copyWith({int? stock, String? iconEmoji}) => Product(
        id: id, name: name, category: category,
        price: price, cost: cost,
        stock: stock ?? this.stock,
        unit: unit, isActive: isActive,
        imageUrl: imageUrl,
        iconEmoji: iconEmoji ?? this.iconEmoji,
        sku: sku ?? this.sku, 
        lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      );
}

class CartItem {
  final Product product;
  int quantity;
  CartItem({required this.product, this.quantity = 1});
  double get subtotal => product.price * quantity;
}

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
  final String? transactionNumber;

  const BakeryTransaction({
    required this.id, required this.items,
    required this.subtotalAmount, required this.discountAmount,
    required this.totalAmount, required this.vatAmount,
    required this.amountPaid, required this.changeAmount,
    required this.paymentMethod, required this.cashierName,
    required this.transactedAt, this.discountCode, this.cardLast4,
    this.transactionNumber,
  });

  String get displayTxNumber {
    if (transactionNumber != null && transactionNumber!.isNotEmpty) {
      return transactionNumber!;
    }
    return '#${id.substring(id.length - 6).toUpperCase()}';
  }
  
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
      transactionNumber: j['transaction_number'] as String?,
    );
  }
}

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

class ProductionBatch {
  final String id;
  final String productId;
  final String productName;
  final int quantityProduced;
  final int quantityWaste;
  final double productionCost;
  final DateTime producedAt;
  final String recordedBy;
  final DateTime? expiryDate; 
  final String batchType; 
  final String? batchNumber;
  final bool isDisposed;  

  const ProductionBatch({
    required this.id, required this.productId, required this.productName,
    required this.quantityProduced, required this.quantityWaste,
    required this.productionCost, required this.producedAt, required this.recordedBy,
    this.expiryDate, this.batchType = 'fresh', this.batchNumber, this.isDisposed = false, 
  });

  int get netProduced => quantityProduced - quantityWaste;
  bool get isFresh    => batchType == 'fresh';
  bool get isLeftover => batchType == 'leftover';

  String get ageStatus {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final batchDay = DateTime(producedAt.year, producedAt.month, producedAt.day);
    final diff = today.difference(batchDay).inDays;

    if (diff == 0) return 'fresh';
    if (diff == 1) return 'day-old';
    return 'leftover';
  }
  factory ProductionBatch.fromJson(Map<String, dynamic> j) => ProductionBatch(
        id:               j['id'] as String,
        productId:        j['product_id'] as String,
        productName:      j['product_name'] as String,
        quantityProduced: (j['quantity_produced'] as num).toInt(),
        quantityWaste:    (j['waste_quantity'] as num?)?.toInt() ?? 0,  
        productionCost:   (j['production_cost'] as num?)?.toDouble() ?? 0.0,
        producedAt:       DateTime.parse(j['recorded_at'] as String).toLocal(), 
        recordedBy:       j['recorded_by'] as String? ?? '',
        expiryDate:       j['expiry_date'] != null        
            ? DateTime.parse(j['expiry_date'] as String).toLocal()
            : null,
        batchType: j['batch_type'] as String? ?? 'fresh',
        batchNumber: j['batch_number'] as String?,
        isDisposed:       j['is_disposed'] as bool? ?? false,  
      );
}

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

class StockAdjustment {
  final String id;
  final String productId;
  final String productName;
  final String reason;
  final double qtyChange;
  final String performedBy;
  final String? notes;
  final DateTime createdAt;

  const StockAdjustment({
    required this.id,
    required this.productId,
    required this.productName,
    required this.reason,
    required this.qtyChange,
    required this.performedBy,
    this.notes,
    required this.createdAt,
  });

  factory StockAdjustment.fromJson(Map<String, dynamic> j) => StockAdjustment(
        id:          j['id'] as String,
        productId:   j['product_id'] as String,
        productName: j['products']?['name'] as String? ?? '-',
        reason:      j['reason'] as String? ?? '-',
        qtyChange:   (j['qty_change'] as num).toDouble(),
        performedBy: j['profiles']?['full_name'] as String? ?? '-',
        notes:       j['notes'] as String?,
        createdAt:   DateTime.parse(j['created_at'] as String).toLocal(),
      );

  bool get isAddition => qtyChange > 0;
}

class MaterialCategory {
  final String id;
  final String name;

  const MaterialCategory({required this.id, required this.name});

  factory MaterialCategory.fromJson(Map<String, dynamic> j) => MaterialCategory(
        id:   j['id'] as String,
        name: j['name'] as String,
      );
}

class RawMaterial {
  final String id;
  final String name;
  final String unit;
  final String category;
  final double stockQty;
  final double lowStockLevel;
  final bool isLow;
  final bool isOut;
  final DateTime? expiryDate;

  const RawMaterial({
    required this.id,
    required this.name,
    required this.unit,
    required this.category,
    required this.stockQty,
    required this.lowStockLevel,
    required this.isLow,
    required this.isOut,
    this.expiryDate, 
  });

  factory RawMaterial.fromJson(Map<String, dynamic> j) {
    final qty = ((j['stock_qty'] ?? 0) as num).toDouble();
    final low = ((j['low_stock_level'] ?? 0) as num).toDouble();
    return RawMaterial(
      id:            j['id'] as String,
      name:          j['name'] as String? ?? '',
      unit:          j['unit'] as String? ?? 'pcs',
      category:      j['material_categories']?['name'] as String? ?? 'Uncategorized',
      stockQty:      qty,
      lowStockLevel: low,
      isLow:         j['is_low_stock'] == true,
      isOut:         qty == 0,
      expiryDate:    j['expiry_date'] != null 
          ? DateTime.tryParse(j['expiry_date'].toString())
          : null,

    );
  }

  
  Map<String, dynamic> toDisplayMap() => {
    'id':              id,
    'name':            name,
    'unit':            unit,
    'category':        category,
    'stock_qty':       stockQty,
    'low_stock_level': lowStockLevel,
    'isLow':           isLow,
    'isOut':           isOut,
    'expiry_date':     expiryDate, 
  };
}

class DailyReport {
  final String id;
  final String reportDate; 
  final DateTime generatedAt;
  final String? aiInsights;
  
  final List<ReorderAlert> reorderAlerts;
  final List<ExpiryRisk> expiryRisks;
  final ProductionRecommendation productionRec;
  final WasteReductionDirective wasteDirective;
  final List<PricingSuggestion> pricingSuggestions;
  final DailyFinancialSummary financialSummary;

  const DailyReport({
    required this.id,
    required this.reportDate,
    required this.generatedAt,
    required this.reorderAlerts,
    required this.expiryRisks,
    required this.productionRec,
    required this.wasteDirective,
    required this.pricingSuggestions,
    required this.financialSummary,
    this.aiInsights,
  });

  factory DailyReport.fromJson(Map<String, dynamic> j) {
    
    Map<String, dynamic> data;
    if (j['data'] is Map) {
      data = j['data'] as Map<String, dynamic>;
    } else if (j['data'] is String) {
      data = jsonDecode(j['data'] as String) as Map<String, dynamic>;
    } else {
      
      data = j;
    }
    
    return DailyReport(
      id: (j['id'] ?? data['id']) as String,
      reportDate: (j['report_date'] ?? data['report_date']) as String,
      generatedAt: DateTime.parse((j['generated_at'] ?? data['generated_at']).toString()).toLocal(),
      reorderAlerts: (data['reorder_alerts'] as List?)?.map((e) => ReorderAlert.fromJson(e as Map<String, dynamic>)).toList() ?? [],
      expiryRisks: (data['expiry_risks'] as List?)?.map((e) => ExpiryRisk.fromJson(e as Map<String, dynamic>)).toList() ?? [],
      productionRec: ProductionRecommendation.fromJson(data['production_recommendation'] as Map<String, dynamic>? ?? {}),
      wasteDirective: WasteReductionDirective.fromJson(data['waste_reduction_directive'] as Map<String, dynamic>? ?? {}),
      pricingSuggestions: (data['pricing_suggestions'] as List?)?.map((e) => PricingSuggestion.fromJson(e as Map<String, dynamic>)).toList() ?? [],
      financialSummary: DailyFinancialSummary.fromJson(data['financial_summary'] as Map<String, dynamic>? ?? {}),
      aiInsights: j['ai_insights'] as String?,

    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'report_date': reportDate,
    'generated_at': generatedAt.toIso8601String(),
    'reorder_alerts': reorderAlerts.map((e) => e.toJson()).toList(),
    'expiry_risks': expiryRisks.map((e) => e.toJson()).toList(),
    'production_recommendation': productionRec.toJson(),
    'waste_reduction_directive': wasteDirective.toJson(),
    'pricing_suggestions': pricingSuggestions.map((e) => e.toJson()).toList(),
    'financial_summary': financialSummary.toJson(),
    'ai_insights': aiInsights,
  };
}

class ReorderAlert {
  final String itemId;
  final String itemName;
  final int currentStock;
  final int lowStockLevel;
  final double consumptionRate; 
  final DateTime projectedRunoutTime;
  final int recommendedBatchSize;
  final String unit;

  const ReorderAlert({
    required this.itemId,
    required this.itemName,
    required this.currentStock,
    required this.lowStockLevel,
    required this.consumptionRate,
    required this.projectedRunoutTime,
    required this.recommendedBatchSize,
    required this.unit,
  });

  factory ReorderAlert.fromJson(Map<String, dynamic> j) => ReorderAlert(
    itemId: j['item_id'] as String,
    itemName: j['item_name'] as String,
    currentStock: (j['current_stock'] as num).toInt(),
    lowStockLevel: (j['low_stock_level'] as num).toInt(),
    consumptionRate: (j['consumption_rate'] as num).toDouble(),
    projectedRunoutTime: DateTime.parse(j['projected_runout_time'] as String).toLocal(),
    recommendedBatchSize: (j['recommended_batch_size'] as num).toInt(),
    unit: j['unit'] as String,
  );

  Map<String, dynamic> toJson() => {
    'item_id': itemId,
    'item_name': itemName,
    'current_stock': currentStock,
    'low_stock_level': lowStockLevel,
    'consumption_rate': consumptionRate,
    'projected_runout_time': projectedRunoutTime.toIso8601String(),
    'recommended_batch_size': recommendedBatchSize,
    'unit': unit,
  };
}

class ExpiryRisk {
  final String batchNumberOrId;
  final String itemName;
  final int remainingQty;
  final DateTime expiryDate;
  final int daysTillExpiry;
  final String recommendedAction; 
  final double estimatedLose; 

  const ExpiryRisk({
    required this.batchNumberOrId,
    required this.itemName,
    required this.remainingQty,
    required this.expiryDate,
    required this.daysTillExpiry,
    required this.recommendedAction,
    required this.estimatedLose,
  });

  factory ExpiryRisk.fromJson(Map<String, dynamic> j) => ExpiryRisk(
    batchNumberOrId: j['batch_number_or_id'] as String,
    itemName: j['item_name'] as String,
    remainingQty: (j['remaining_qty'] as num).toInt(),
    expiryDate: DateTime.parse(j['expiry_date'] as String).toLocal(),
    daysTillExpiry: (j['days_till_expiry'] as num).toInt(),
    recommendedAction: j['recommended_action'] as String,
    estimatedLose: (j['estimated_lose'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'batch_number_or_id': batchNumberOrId,
    'item_name': itemName,
    'remaining_qty': remainingQty,
    'expiry_date': expiryDate.toIso8601String(),
    'days_till_expiry': daysTillExpiry,
    'recommended_action': recommendedAction,
    'estimated_lose': estimatedLose,
  };
}

class ProductionRecommendation {
  final String recommendation; 
  final String reasoning; 
  final double suggestedPercentChange; 
  final String comparedPeriod; 

  const ProductionRecommendation({
    required this.recommendation,
    required this.reasoning,
    required this.suggestedPercentChange,
    required this.comparedPeriod,
  });

  factory ProductionRecommendation.fromJson(Map<String, dynamic> j) => ProductionRecommendation(
    recommendation: j['recommendation'] as String? ?? '—',
    reasoning: j['reasoning'] as String? ?? '—',
    suggestedPercentChange: (j['suggested_percent_change'] as num?)?.toDouble() ?? 0.0,
    comparedPeriod: j['compared_period'] as String? ?? '—',
  );

  Map<String, dynamic> toJson() => {
    'recommendation': recommendation,
    'reasoning': reasoning,
    'suggested_percent_change': suggestedPercentChange,
    'compared_period': comparedPeriod,
  };
}

class WasteReductionDirective {
  final List<SlowMovingSku> slowMovingSkus; 
  final String directive; 
  final String explanation;

  const WasteReductionDirective({
    required this.slowMovingSkus,
    required this.directive,
    required this.explanation,
  });

  factory WasteReductionDirective.fromJson(Map<String, dynamic> j) => WasteReductionDirective(
    slowMovingSkus: (j['slow_moving_skus'] as List?)?.map((e) => SlowMovingSku.fromJson(e as Map<String, dynamic>)).toList() ?? [],
    directive: j['directive'] as String? ?? '—',
    explanation: j['explanation'] as String? ?? '—',
  );

  Map<String, dynamic> toJson() => {
    'slow_moving_skus': slowMovingSkus.map((e) => e.toJson()).toList(),
    'directive': directive,
    'explanation': explanation,
  };
}

class SlowMovingSku {
  final String itemId;
  final String itemName;
  final int weeklyMovement;
  final double turnoverRate;
  final String suggestedReductionPercent; 

  const SlowMovingSku({
    required this.itemId,
    required this.itemName,
    required this.weeklyMovement,
    required this.turnoverRate,
    required this.suggestedReductionPercent,
  });

  factory SlowMovingSku.fromJson(Map<String, dynamic> j) => SlowMovingSku(
    itemId: j['item_id'] as String,
    itemName: j['item_name'] as String,
    weeklyMovement: (j['weekly_movement'] as num).toInt(),
    turnoverRate: (j['turnover_rate'] as num).toDouble(),
    suggestedReductionPercent: j['suggested_reduction_percent'] as String,
  );

  Map<String, dynamic> toJson() => {
    'item_id': itemId,
    'item_name': itemName,
    'weekly_movement': weeklyMovement,
    'turnover_rate': turnoverRate,
    'suggested_reduction_percent': suggestedReductionPercent,
  };
}

class PricingSuggestion {
  final String itemId;
  final String itemName;
  final double currentPrice;
  final double suggestedPrice;
  final double priceChange; 
  final String reasoning;
  final double potentialMarginGain;

  const PricingSuggestion({
    required this.itemId,
    required this.itemName,
    required this.currentPrice,
    required this.suggestedPrice,
    required this.priceChange,
    required this.reasoning,
    required this.potentialMarginGain,
  });

  factory PricingSuggestion.fromJson(Map<String, dynamic> j) => PricingSuggestion(
    itemId: j['item_id'] as String,
    itemName: j['item_name'] as String,
    currentPrice: (j['current_price'] as num).toDouble(),
    suggestedPrice: (j['suggested_price'] as num).toDouble(),
    priceChange: (j['price_change'] as num).toDouble(),
    reasoning: j['reasoning'] as String,
    potentialMarginGain: (j['potential_margin_gain'] as num).toDouble(),
  );

  Map<String, dynamic> toJson() => {
    'item_id': itemId,
    'item_name': itemName,
    'current_price': currentPrice,
    'suggested_price': suggestedPrice,
    'price_change': priceChange,
    'reasoning': reasoning,
    'potential_margin_gain': potentialMarginGain,
  };
}

class DailyFinancialSummary {
  final double totalRevenue;      
  final double costOfGoodsSold;   
  final double productionExpenses; 
  final double totalExpenses;      
  final double grossProfit;        
  final double netProfit;          
  final double grossMarginPercent; 
  final double netMarginPercent;   
  final int transactionCount;      
  final int itemsUnitsSold;        
  
  const DailyFinancialSummary({
    required this.totalRevenue,
    required this.costOfGoodsSold,
    required this.productionExpenses,
    required this.totalExpenses,
    required this.grossProfit,
    required this.netProfit,
    required this.grossMarginPercent,
    required this.netMarginPercent,
    required this.transactionCount,
    required this.itemsUnitsSold,
  });

  factory DailyFinancialSummary.fromJson(Map<String, dynamic> j) => DailyFinancialSummary(
    totalRevenue:       (j['total_revenue'] as num?)?.toDouble() ?? 0.0,
    costOfGoodsSold:    (j['cost_of_goods_sold'] as num?)?.toDouble() ?? 0.0,
    productionExpenses: (j['production_expenses'] as num?)?.toDouble() ?? 0.0,
    totalExpenses:      (j['total_expenses'] as num?)?.toDouble() ?? 0.0,
    grossProfit:        (j['gross_profit'] as num?)?.toDouble() ?? 0.0,
    netProfit:          (j['net_profit'] as num?)?.toDouble() ?? 0.0,
    grossMarginPercent: (j['gross_margin_percent'] as num?)?.toDouble() ?? 0.0,
    netMarginPercent:   (j['net_margin_percent'] as num?)?.toDouble() ?? 0.0,
    transactionCount:   (j['transaction_count'] as num?)?.toInt() ?? 0,
    itemsUnitsSold:     (j['items_units_sold'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'total_revenue':       totalRevenue,
    'cost_of_goods_sold':  costOfGoodsSold,
    'production_expenses': productionExpenses,
    'total_expenses':      totalExpenses,
    'gross_profit':        grossProfit,
    'net_profit':          netProfit,
    'gross_margin_percent': grossMarginPercent,
    'net_margin_percent':  netMarginPercent,
    'transaction_count':   transactionCount,
    'items_units_sold':    itemsUnitsSold,
  };
}