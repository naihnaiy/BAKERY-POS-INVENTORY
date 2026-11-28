import 'package:intl/intl.dart';
import '../models.dart';

class AnalysisHelper {
  
  static DailyReport generateDailyReport({
    required List<Product> products,
    required List<TransactionItem> todayTransactions,
    required List<BakeryTransaction> todayFullTransactions,
    required List<ProductionBatch> productionBatches,
    required List<RawMaterial> materials,
  }) {
    final today = DateTime.now();
    final reportDate = _formatDate(today);

    return DailyReport(
      id: 'report_${reportDate}_${DateTime.now().millisecondsSinceEpoch}',
      reportDate: reportDate,
      generatedAt: today,
      reorderAlerts: _generateReorderAlerts(products, todayTransactions),
      expiryRisks: _generateExpiryRisks(productionBatches, materials, products),
      productionRec: _generateProductionRecommendation(todayTransactions, productionBatches),
      wasteDirective: _generateWasteReductionDirective(products, todayTransactions),
      pricingSuggestions: _generatePricingSuggestions(products, todayTransactions),
      financialSummary: _generateFinancialSummary(todayTransactions, todayFullTransactions, productionBatches, products),
    );
  }

  static List<ReorderAlert> _generateReorderAlerts(
    List<Product> products,
    List<TransactionItem> todayTransactions,
  ) {
    final alerts = <ReorderAlert>[];

    for (final product in products) {
      if (product.isOutOfStock || product.isLowStock) {
        
        final consumed = todayTransactions
            .where((t) => t.productId == product.id)
            .fold<int>(0, (sum, t) => sum + t.quantity);

        double hourlyRate;
        DateTime projectedTime;
        int recommendedBatch;

        if (consumed > 0) {          
        final now = DateTime.now();
        final businessOpen = DateTime(now.year, now.month, now.day, 6); // 6 AM
        final elapsedHours = now.difference(businessOpen).inMinutes / 60.0;
        final safeHours = elapsedHours.clamp(1.0, 16.0);
        hourlyRate = consumed / safeHours; 
          final hoursUntilStockout = product.stock > 0
              ? product.stock / hourlyRate
              : 0.0;
          projectedTime = DateTime.now().add(Duration(hours: hoursUntilStockout.ceil()),);
          recommendedBatch = (consumed * 1.5).ceil();
        } else {
          hourlyRate = 0.0;
          projectedTime = DateTime.now(); 
          recommendedBatch = product.isOutOfStock ? 20 : 10;
        }
        alerts.add(ReorderAlert(
          itemId: product.id,
          itemName: product.name,
          currentStock: product.stock,
          lowStockLevel: product.lowStockThreshold ?? 10,
          consumptionRate: hourlyRate,
          projectedRunoutTime: projectedTime,
          recommendedBatchSize: recommendedBatch,
          unit: product.unit,
        ));
      }
    }

    
    alerts.sort((a, b) => a.projectedRunoutTime.compareTo(b.projectedRunoutTime));
    return alerts;
  }

  static List<ExpiryRisk> _generateExpiryRisks(
    List<ProductionBatch> batches,
    List<RawMaterial> materials,
    List<Product> products, 
  ) {
    final risks = <ExpiryRisk>[];
    final now = DateTime.now();

    
    for (final batch in batches) {
      if (batch.expiryDate == null) continue;

      final expiryDate = batch.expiryDate!;
      final daysTillExpiry = expiryDate.difference(now).inDays;

      
      if (daysTillExpiry <= 2 && daysTillExpiry >= -1 && batch.netProduced > 0) {
        final action = _recommendExpiryAction(batch.netProduced, batch.productName);
        final matched = products.firstWhere(
          (p) => p.id == batch.productId,
          orElse: () => Product(id: '', name: '', category: '', price: 0, cost: 0, stock: 0),
        );
        final estimatedLoss = batch.netProduced * matched.cost.toDouble(); // ✅
        risks.add(ExpiryRisk(
          batchNumberOrId: batch.batchNumber ?? batch.id.substring(0, 6),
          itemName: batch.productName,
          remainingQty: batch.netProduced,
          expiryDate: expiryDate,
          daysTillExpiry: daysTillExpiry,
          recommendedAction: action,
          estimatedLose: estimatedLoss,
        ));
      }
    }

    for (final material in materials) {
      if (material.expiryDate == null) continue;

      final expiryDate = material.expiryDate!;
      final daysTillExpiry = expiryDate.difference(now).inDays;

      
      if (daysTillExpiry <= 7 && daysTillExpiry >= -1 && material.stockQty > 0) {
        final action = 'Use immediately or consider for discounted bundles';

        risks.add(ExpiryRisk(
          batchNumberOrId: material.id.substring(0, 6),
          itemName: material.name,
          remainingQty: material.stockQty.toInt(),
          expiryDate: expiryDate,
          daysTillExpiry: daysTillExpiry,
          recommendedAction: action,
          estimatedLose: 0.0,
        ));
      }
    }
    
    risks.sort((a, b) => a.daysTillExpiry.compareTo(b.daysTillExpiry));
    return risks;
  }

  static String _recommendExpiryAction(int remainingQty, String itemName) {
    if (remainingQty < 10) {
      return 'Offer as "Last Chance" special or bundle with other items';
    } else if (remainingQty < 30) {
      return 'Apply 15-20% discount to clear stock';
    } else {
      return 'Apply 25-30% discount or run "Buy 2 Get 1" promo';
    }
  }
  
static ProductionRecommendation _generateProductionRecommendation(
  List<TransactionItem> todayTransactions,
  List<ProductionBatch> productionBatches,
) {
  final productDemand = <String, int>{};
  for (final txn in todayTransactions) {
    productDemand[txn.productId] =
        (productDemand[txn.productId] ?? 0) + txn.quantity;
  }

  final totalProduced = productionBatches
      .fold<int>(0, (sum, b) => sum + b.netProduced);

  final totalDemand = productDemand.values.fold<int>(0, (sum, qty) => sum + qty);

  String recommendation = '—';
  String reasoning = '—';
  double percentChange = 0.0;
  String comparedPeriod = '—';

  if (totalDemand > 0 && totalProduced > 0) {
    final gapPercent = ((totalDemand - totalProduced) / totalProduced * 100);

    if (totalDemand > totalProduced * 1.2) {
      percentChange = gapPercent.clamp(10.0, 50.0).roundToDouble();
      recommendation = 'Increase production by ${percentChange.toStringAsFixed(0)}%';
      reasoning = 'Today\'s demand exceeded production by ${gapPercent.toStringAsFixed(0)}%. '
          'Recommend scaling up tomorrow\'s batch accordingly.';
      comparedPeriod = 'Today\'s actual demand vs. produced';
    } else if (totalDemand < totalProduced * 0.7) {
      percentChange = gapPercent.clamp(-40.0, -10.0).roundToDouble();
      recommendation = 'Decrease production by ${percentChange.abs().toStringAsFixed(0)}%';
      reasoning = 'Today\'s demand was ${gapPercent.abs().toStringAsFixed(0)}% below production. '
          'Reducing batch sizes tomorrow will cut waste.';
      comparedPeriod = 'Today\'s actual demand vs. produced';
    } else {
      recommendation = 'Maintain current production levels';
      reasoning = 'Demand and supply are well-balanced today '
          '(${gapPercent.abs().toStringAsFixed(0)}% variance).';
      comparedPeriod = 'Today\'s actual demand vs. produced';
    }
  } else if (totalProduced == 0 && totalDemand > 0) {
    recommendation = 'No production recorded today';
    reasoning = 'Sales exist but no production batches were logged. Check batch entries.';
    comparedPeriod = '—';
  } else if (totalDemand == 0) {
    recommendation = 'No sales data yet';
    reasoning = 'Generate the report after business hours for accurate recommendations.';
    comparedPeriod = '—';
  }

  return ProductionRecommendation(
    recommendation: recommendation,
    reasoning: reasoning,
    suggestedPercentChange: percentChange,
    comparedPeriod: comparedPeriod,
  );
}
static WasteReductionDirective _generateWasteReductionDirective(
  List<Product> products,
  List<TransactionItem> todayTransactions,
) {
  final todayMovement = <String, int>{};

  for (final product in products) {
    final sold = todayTransactions
        .where((t) => t.productId == product.id)
        .fold<int>(0, (sum, t) => sum + t.quantity);
    todayMovement[product.id] = sold;
  }

  final slowMovers = products
      .map((p) => MapEntry(p, todayMovement[p.id] ?? 0))
      .where((e) => e.value >= 0 && e.value < 3)
      .toList()
    ..sort((a, b) => a.value.compareTo(b.value));

  final bottom3 = slowMovers.take(3).toList();

  final slowMovingSkus = bottom3.map((entry) {
    final product = entry.key;
    final unitsSoldToday = entry.value;

    return SlowMovingSku(
      itemId: product.id,
      itemName: product.name,
      weeklyMovement: unitsSoldToday,         
      turnoverRate: unitsSoldToday.toDouble(),
      suggestedReductionPercent: unitsSoldToday < 2 ? '40%' : '20%',
    );
  }).toList();

  return WasteReductionDirective(
    slowMovingSkus: slowMovingSkus,
    directive: slowMovingSkus.isNotEmpty
        ? 'Reduce batch sizes for slow-moving items by 20-40%'
        : 'No significant waste reduction needed',
    explanation: slowMovingSkus.isNotEmpty
        ? 'These items had low sales today. Smaller batch sizes will reduce expiry waste.'
        : 'Current production is well-aligned with demand.',
  );
}

static List<PricingSuggestion> _generatePricingSuggestions(
  List<Product> products,
  List<TransactionItem> todayTransactions,
) {
  final suggestions = <PricingSuggestion>[];
  final demandMap = <String, int>{};

  for (final product in products) {
    final sold = todayTransactions
        .where((t) => t.productId == product.id)
        .fold<int>(0, (sum, t) => sum + t.quantity);
    demandMap[product.id] = sold;
  }

  // ── INCREASE suggestions: top sellers ───────────────────────────────
  final soldProducts = products.where((p) => (demandMap[p.id] ?? 0) > 0).toList();

  final sellThroughMap = <String, double>{};
  for (final product in soldProducts) {
    final sold = demandMap[product.id] ?? 0;
    final total = sold + product.stock;
    sellThroughMap[product.id] = total > 0 ? sold / total : 0.0;
  }

  soldProducts.sort((a, b) {
    final stA = sellThroughMap[a.id] ?? 0.0;
    final stB = sellThroughMap[b.id] ?? 0.0;
    if ((stB - stA).abs() > 0.05) return stB.compareTo(stA);
    return (demandMap[b.id] ?? 0).compareTo(demandMap[a.id] ?? 0);
  });

  final topCount = ((soldProducts.length * 0.3).ceil()).clamp(1, 3);
  final topSellers = soldProducts.take(topCount).toList();

  for (final product in topSellers) {
    final demand = demandMap[product.id] ?? 0;
    final sellThrough = sellThroughMap[product.id] ?? 0.0;
    final sellThroughPct = (sellThrough * 100).toStringAsFixed(0);

    double increase;
    if (product.price < 20)       increase = 0.25;
    else if (product.price < 50)  increase = 0.50;
    else if (product.price < 100) increase = 1.25;
    else                          increase = 1.50;

    final newPrice = product.price + increase;
    final potentialGain = increase * demand;

    final String reasoning;
    if (sellThrough >= 0.80) {
      reasoning = '📈 Price Increase Watch — $demand units sold today with $sellThroughPct% sell-through. '
          'This product is nearly sold out — strong demand signal. '
          'Do not increase yet. If this pattern holds for 2–3 months, '
          'a ₱${increase.toStringAsFixed(2)} increase '
          '(₱${product.price.toStringAsFixed(2)} → ₱${newPrice.toStringAsFixed(2)}) '
          'is justified. Potential daily gain: ~₱${potentialGain.toStringAsFixed(2)}.';
    } else if (sellThrough >= 0.50) {
      reasoning = '📈 Price Increase Watch — $demand units sold today with $sellThroughPct% sell-through. '
          'Selling well but stock remains. Monitor for 2-3 months — '
          'if sell-through stays above 50%, consider raising by ₱${increase.toStringAsFixed(2)} '
          '(₱${product.price.toStringAsFixed(2)} → ₱${newPrice.toStringAsFixed(2)}). '
          'Potential daily gain: ~₱${potentialGain.toStringAsFixed(2)}.';
    } else {
      reasoning = '📈 Price Increase Watch — $demand units sold today with $sellThroughPct% sell-through. '
          'Top seller but significant stock remains. Watch for 2–3 months before '
          'a ₱${increase.toStringAsFixed(2)} adjustment '
          '(₱${product.price.toStringAsFixed(2)} → ₱${newPrice.toStringAsFixed(2)}). '
          'Potential daily gain: ~₱${potentialGain.toStringAsFixed(2)}.';
    }

    suggestions.add(PricingSuggestion(
      itemId: product.id,
      itemName: product.name,
      currentPrice: product.price,
      suggestedPrice: newPrice,
      priceChange: increase,
      reasoning: reasoning,
      potentialMarginGain: potentialGain,
    ));
  }

  final slowMovers = products.where((p) {
    final sold = demandMap[p.id] ?? 0;
    return sold == 0 && p.stock > 0 && !p.isOutOfStock;
  }).toList();

  final increaseIds = topSellers.map((p) => p.id).toSet();
  final reductionCandidates = slowMovers
      .where((p) => !increaseIds.contains(p.id))
      .take(2)
      .toList();

  for (final product in reductionCandidates) {
    final reduction = product.price < 20 ? 0.50 : 1.00;
    final newPrice = product.price - reduction;

    if (newPrice <= product.cost) continue;

    final String reasoning;
    if (product.stock > (product.lowStockThreshold ?? 10) * 2) {
      reasoning = '📉 Price Reduction Suggested — 0 units sold today with ${product.stock} ${product.unit} still in stock. '
          'High inventory with no movement increases expiry risk. '
          'A temporary ₱${reduction.toStringAsFixed(2)} reduction '
          '(₱${product.price.toStringAsFixed(2)} → ₱${newPrice.toStringAsFixed(2)}) '
          'can stimulate demand and clear stock before it expires.';
    } else {
      reasoning = '📉 Price Reduction Suggested — 0 units sold today with ${product.stock} ${product.unit} remaining. '
          'No customer interest at current price. '
          'Try a ₱${reduction.toStringAsFixed(2)} temporary reduction '
          '(₱${product.price.toStringAsFixed(2)} → ₱${newPrice.toStringAsFixed(2)}) '
          'to boost movement and reduce waste risk.';
    }

    suggestions.add(PricingSuggestion(
      itemId: product.id,
      itemName: product.name,
      currentPrice: product.price,
      suggestedPrice: newPrice,
      priceChange: -reduction,
      reasoning: reasoning,
      potentialMarginGain: -(reduction * product.stock.toDouble()),
    ));
  }

  suggestions.sort((a, b) => b.potentialMarginGain.compareTo(a.potentialMarginGain));
  return suggestions.take(5).toList();
}
  static String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  static String formatDateReadable(DateTime date) {
    return DateFormat('MMM d, yyyy').format(date);
  }

  static String formatDateShort(DateTime date) {
    return DateFormat('MMM d').format(date);
  }

  static String formatTimeReadable(DateTime dateTime) {
    return DateFormat('h:mm a').format(dateTime);
  }
  
static DailyFinancialSummary _generateFinancialSummary(
  List<TransactionItem> todayTransactionItems,
  List<BakeryTransaction> todayFullTransactions,
  List<ProductionBatch> productionBatches,
  List<Product> products,
) {
  final totalRevenue = todayFullTransactions.fold<double>(
    0.0, (sum, t) => sum + t.totalAmount,
  );

  final costOfGoodsSold = todayTransactionItems.fold<double>(
    0.0,
    (sum, item) {
      final product = products.firstWhere(
        (p) => p.id == item.productId,
        orElse: () => Product(id: '', name: '', category: '', price: 0, cost: 0, stock: 0),
      );
      return sum + (product.cost * item.quantity);
    },
  );

  final productionExpenses = productionBatches.fold<double>(
    0.0, (sum, batch) => sum + batch.productionCost,
  );

  final totalExpenses = costOfGoodsSold;
  final grossProfit = totalRevenue - costOfGoodsSold;
  final netProfit = totalRevenue - totalExpenses;

  final grossMarginPercent = totalRevenue > 0
      ? (grossProfit / totalRevenue) * 100
      : 0.0;

  final netMarginPercent = totalRevenue > 0
      ? (netProfit / totalRevenue) * 100
      : 0.0;

  final transactionCount = todayFullTransactions.length;
  final itemsUnitsSold = todayTransactionItems.fold<int>(
    0, (sum, item) => sum + item.quantity,
  );

  return DailyFinancialSummary(
    totalRevenue: totalRevenue,
    costOfGoodsSold: costOfGoodsSold,
    productionExpenses: productionExpenses, 
    totalExpenses: totalExpenses,
    grossProfit: grossProfit,
    netProfit: netProfit,
    grossMarginPercent: grossMarginPercent,
    netMarginPercent: netMarginPercent,
    transactionCount: transactionCount,
    itemsUnitsSold: itemsUnitsSold,
  );
}
}
