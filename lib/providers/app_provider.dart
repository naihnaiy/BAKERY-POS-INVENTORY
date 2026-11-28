import 'dart:convert';
import 'dart:typed_data'; 
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models.dart';
import '../utils/analysis_helper.dart';

/// Name of the deployed Supabase Edge Function that creates staff accounts.
/// Source: supabase/functions/create-staff/index.ts — it was deployed from the
/// dashboard under the auto-generated name "swift-task". If you redeploy it
/// with a different name, change this one string.
const String kCreateStaffFunction = 'swift-task';

class AppProvider extends ChangeNotifier {
  BakeryUser? currentUser;
  List<Product> products = [];
  List<CartItem> cart = [];
  List<BakeryTransaction> allTransactions = [];
  List<ProductionBatch> productionBatches = [];
  List<Map<String, String>> chatHistory = [];
  bool loadingChat = false;
  DashboardStats stats = const DashboardStats();
  bool isLoading = false;
  String? error;
  String? errorMessage;

  int? _pendingNavIndex;
  String? pendingProductId;

  void navigateToProduction({String? productId}) {
    pendingProductId = productId;
    _pendingNavIndex = 3;
    notifyListeners();
  }

  int? consumeNavIndex() {
    final idx = _pendingNavIndex;
    _pendingNavIndex = null;
    return idx;
  }

  List<DiscountCode> discountCodes = [
    const DiscountCode(code: 'OWNER20', percent: 20),
    const DiscountCode(code: 'SAVE10',  percent: 10),
  ];
  DiscountCode? appliedDiscount;

  SupabaseClient get _db => Supabase.instance.client;
  SupabaseClient get supabase => _db;

  AppProvider() {
    // Keep the tablet/desktop UI in sync when the phone UI logs out.
    _db.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedOut && currentUser != null) {
        currentUser = null;
        cart.clear();
        notifyListeners();
      }
    });
  }
  

  Future<void> login(String email, String password) async {
    isLoading = true; error = null; notifyListeners();
    try {
      final res = await _db.auth.signInWithPassword(
          email: email.trim(), password: password);
      final authUser = res.user;
      if (authUser == null) throw Exception('Login failed. Please try again.');
      await _loadSignedInUser(authUser, email);
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('network') || msg.contains('socket') || msg.contains('connection')) {
        error = 'Network error. Please check your connection.';
      } else {
        error = 'Invalid email or password. Please try again.';
      }
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Loads the profile + data for an already-authenticated Supabase user.
  Future<void> _loadSignedInUser(User authUser, String fallbackEmail) async {
    final profile = await _db
        .from('profiles')
        .select('id, role, full_name, is_active, pin')
        .eq('id', authUser.id)
        .maybeSingle();

    final userEmail = authUser.email ?? fallbackEmail;

    if (profile == null) {
      currentUser = BakeryUser(
          id: authUser.id, email: userEmail,
          role: 'owner', fullName: 'Admin', isActive: true);
    } else {
      currentUser = BakeryUser.fromProfileJson({...profile, 'email': userEmail});
    }

    if (!currentUser!.isActive) {
      await _db.auth.signOut();
      currentUser = null;
      throw Exception('Account deactivated. Contact the owner.');
    }

    await loadProducts();
    await Future.wait([loadBatches(), loadAdjustmentLog()]);
    if (currentUser!.isOwnerOrManager) await loadDashboard();
    await loadAllTransactions(filter: 'all');
  }

  bool _restoring = false;

  /// Picks up a Supabase session created elsewhere (e.g. the phone UI's own
  /// login, or a page reload) so the tablet/desktop UI doesn't ask again.
  Future<void> restoreSession() async {
    final authUser = _db.auth.currentUser;
    if (authUser == null || currentUser != null || _restoring) return;
    _restoring = true;
    isLoading = true; notifyListeners();
    try {
      await _loadSignedInUser(authUser, authUser.email ?? '');
    } catch (e) {
      debugPrint('restoreSession failed: $e');
      currentUser = null;
    } finally {
      _restoring = false;
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await _db.auth.signOut();
    currentUser = null;
    cart.clear(); 
    products.clear();
    batches.clear();    
    adjustmentLog.clear();
    allTransactions.clear(); appliedDiscount = null;
    notifyListeners();
  }

  Future<void> loadProducts() async {
    isLoading = true; errorMessage = null; notifyListeners();
    try {
      final rows = await _db
          .from('products')
          .select('id,name,category,price,cost,stock,unit,is_active,image_url, sku, low_stock_threshold')
          .eq('is_active', true)
          .order('category')
          .order('name');
      products = (rows as List)
          .map((r) => Product.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      errorMessage = 'Failed to load products: $e';
      debugPrint('loadProducts error: $e');
    } finally {
      isLoading = false; notifyListeners();
    }
  }

  Future<bool> addProduct(Map<String, dynamic> data) async {
    try {
      final row = await _db.from('products').insert(data).select().single();
      products.add(Product.fromJson(row));
      products.sort((a, b) => a.name.compareTo(b.name));
      notifyListeners(); return true;
    } catch (e) {
      errorMessage = 'Failed to add product: $e';
      notifyListeners(); return false;
    }
  }

  Future<bool> updateProduct(String id, Map<String, dynamic> data) async {
    try {
      final row = await _db.from('products').update(data).eq('id', id).select().single();
      final idx = products.indexWhere((p) => p.id == id);
      if (idx != -1) {
        products[idx] = Product.fromJson(row);
        products.sort((a, b) => a.name.compareTo(b.name));
      }
      notifyListeners(); return true;
    } catch (e) {
      errorMessage = 'Failed to update product: $e';
      notifyListeners(); return false;
    }
  }

  Future<List<Product>> loadArchivedProducts() async {
    try {
      final rows = await _db
          .from('products')
          .select('id,name,category,price,cost,stock,unit,is_active,image_url,sku')
          .eq('is_active', false)
          .order('name');
      return (rows as List)
          .map((r) => Product.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('loadArchivedProducts error: $e');
      return [];
    }
  }
  Future<bool> archiveProduct(String id) async {
    try {
      await _db.from('products').update({'is_active': false}).eq('id', id);
      products.removeWhere((p) => p.id == id);
      notifyListeners(); return true;
    } catch (e) {
      errorMessage = 'Failed to archive product: $e';
      notifyListeners(); return false;
    }
  }
  Future<bool> restoreProduct(String id) async {
    try {
      await _db.from('products').update({'is_active': true}).eq('id', id);
      await loadProducts(); // reload active list
      notifyListeners(); return true;
    } catch (e) {
      errorMessage = 'Failed to restore product: $e';
      notifyListeners(); return false;
    }
  }

Future<bool> deleteProduct(String id) async {
  try {
    final row = await _db.from('products').select('name').eq('id', id).maybeSingle();
    final productName = row?['name'] as String? ?? 'Unknown Product';
    await _db
        .from('product_stock_adjustments')
        .update({
          'product_id': null,
          'product_name_snapshot': productName, 
        })
        .eq('product_id', id);

    await _db
        .from('production_records')
        .update({'product_id': null})
        .eq('product_id', id);

    await _db
        .from('products')
        .delete()
        .eq('id', id);

    products.removeWhere((p) => p.id == id);
    notifyListeners();
    return true;
  } catch (e) {
    debugPrint('deleteProduct ERROR: $e');
    errorMessage = 'Failed to delete product: $e';
    notifyListeners();
    return false;
  }
}
  Future<String?> uploadProductImage(Uint8List bytes, String productId) async {
    try {
      final path = 'products/$productId.jpg';
      await _db.storage
          .from('product-images')
          .uploadBinary(path, bytes,
              fileOptions: const FileOptions(
                  contentType: 'image/jpeg', upsert: true));
      final url = _db.storage
          .from('product-images')
          .getPublicUrl(path);
      return url;
    } catch (e) {
      errorMessage = 'Image upload failed: $e';
      return null;
    }
  }

  void addToCart(Product product) {
    final idx = cart.indexWhere((c) => c.product.id == product.id);
    if (idx >= 0) {
      if (cart[idx].quantity < product.stock) cart[idx].quantity++;
    } else {
      if (product.stock > 0) cart.add(CartItem(product: product));
    }
    notifyListeners();
  }

  void removeFromCart(String productId) {
    cart.removeWhere((c) => c.product.id == productId);
    notifyListeners();
  }

  void updateCartQty(String productId, int qty) {
    final idx = cart.indexWhere((c) => c.product.id == productId);
    if (idx >= 0) {
      if (qty <= 0) {
        cart.removeAt(idx);
      } else {
        cart[idx].quantity = qty.clamp(1, cart[idx].product.stock);
      }
    }
    notifyListeners();
  }

  void clearCart() { cart.clear(); appliedDiscount = null; notifyListeners(); }

  double get cartSubtotal    => cart.fold(0.0, (s, c) => s + c.subtotal);
  double get discountAmount  => appliedDiscount != null
      ? cartSubtotal * (appliedDiscount!.percent / 100) : 0.0;
  double get cartAfterDiscount => cartSubtotal - discountAmount;
  double get vatAmount       => cartAfterDiscount * 0.12 / 1.12;
  double get cartTotal       => cartAfterDiscount;

  bool applyDiscountCode(String code) {
    final found = discountCodes.where((d) =>
        d.code.toUpperCase() == code.trim().toUpperCase() && d.isActive).firstOrNull;
    if (found != null) { appliedDiscount = found; notifyListeners(); return true; }
    return false;
  }

  void removeDiscount() { appliedDiscount = null; notifyListeners(); }

  Future<BakeryTransaction?> checkout({
    required double amountPaid,
    required String paymentMethod,
    String? cardLast4,
  }) async {
    if (cart.isEmpty) return null;

    final txId     = const Uuid().v4();
    final total    = cartTotal;
    final change   = paymentMethod == 'Cash' ? amountPaid - total : 0.0;
    final vat      = vatAmount;
    final subtotal = cartSubtotal;
    final discount = discountAmount;

    final items = cart.map((c) => {
      'product_id':   c.product.id,
      'product_name': c.product.name,
      'unit_price':   c.product.price,
      'quantity':     c.quantity,
      'subtotal':     c.subtotal,
    }).toList();

    final itemsJson = jsonEncode(items);
    
    bool checkoutDone = false;
    try {
      await _db.rpc('process_checkout', params: {
        'p_transaction_id':  txId,
        'p_total_amount':    total,
        'p_amount_paid':     amountPaid,
        'p_change_amount':   change,
        'p_payment_method':  paymentMethod,
        'p_cashier_name':    currentUser?.displayName ?? 'Cashier',
        'p_items':           itemsJson,  
        'p_discount_amount': discount,
        'p_discount_code':   appliedDiscount?.code,
      });
      checkoutDone = true;
    } catch (e) {
      final msg = e.toString();
      
      
      final isNotFound = msg.contains('PGRST202') ||
          msg.contains('Could not find') ||
          msg.contains('22023') ||
          msg.contains('cannot extract elements from a scalar');
      if (!isNotFound) rethrow;
      debugPrint('9-param checkout failed, trying 7-param: $e');
    }

    
    if (!checkoutDone) {
      await _db.rpc('process_checkout', params: {
        'p_transaction_id': txId,
        'p_total_amount':   total,
        'p_amount_paid':    amountPaid,
        'p_change_amount':  change,
        'p_payment_method': paymentMethod,
        'p_cashier_name':   currentUser?.displayName ?? 'Cashier',
        'p_items':          itemsJson,
      });
    }

    final txItems = cart.asMap().entries.map((e) => TransactionItem(
          id: const Uuid().v4(), transactionId: txId,
          productId:   e.value.product.id,
          productName: e.value.product.name,
          unitPrice:   e.value.product.price,
          quantity:    e.value.quantity,
          subtotal:    e.value.subtotal,
        )).toList();

    final tx = BakeryTransaction(
      id: txId, items: txItems,
      subtotalAmount: subtotal, discountAmount: discount,
      totalAmount: total, vatAmount: vat,
      amountPaid: amountPaid, changeAmount: change,
      paymentMethod: paymentMethod,
      cashierName: currentUser?.displayName ?? 'Cashier',
      transactedAt: DateTime.now(),
      discountCode: appliedDiscount?.code,
      cardLast4: cardLast4,
    );

    clearCart();
    await loadProducts();
    await Future.wait([loadBatches(), loadAdjustmentLog()]);
    await loadAllTransactions();
    if (currentUser?.isOwnerOrManager == true) await loadDashboard();
    return tx;
  }

  Future<void> loadAllTransactions({String filter = 'today'}) async {
    try {
      final now = DateTime.now();
      DateTime? start;
      switch (filter) {
        case 'today': start = DateTime(now.year, now.month, now.day); break;
        case 'week':  start = now.subtract(const Duration(days: 7)); break;
        case 'month': start = DateTime(now.year, now.month, 1); break;
        case 'year':  start = DateTime(now.year, 1, 1); break;
        default:      start = null;
      }
      dynamic q = _db.from('transactions').select('*, transaction_items(*)');
      if (start != null) q = q.gte('transacted_at', start.toIso8601String());
      q = q.order('transacted_at', ascending: false);
      final List<dynamic> response = await q;
      if (response.isNotEmpty) debugPrint('🔍 first row: ${response.first}');
      allTransactions = _parseTx(response);

    } catch (e) {
      debugPrint('Error loading transactions: $e');
    } finally {
      notifyListeners();
    }
  }

  List<BakeryTransaction> _parseTx(List rows) => rows.map((row) {
        final r = row as Map<String, dynamic>;
        final items = ((r['transaction_items'] as List?) ?? [])
            .map((i) => TransactionItem.fromJson(i as Map<String, dynamic>))
            .toList();
        return BakeryTransaction.fromJson(r, items);
      }).toList();

  List<BakeryTransaction> get todayTransactions {
    final today = DateTime.now();
    return allTransactions.where((tx) =>
        tx.transactedAt.year  == today.year &&
        tx.transactedAt.month == today.month &&
        tx.transactedAt.day   == today.day).toList();
  }

  List<MapEntry<String, int>> get topSellers {
    final Map<String, int> counts = {};
    for (final tx in todayTransactions) {
      for (final item in tx.items) {
        counts[item.productName] = (counts[item.productName] ?? 0) + item.quantity;
      }
    }
    return counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  
  Future<void> loadDashboard() async {
    try {
      final row = await _db.from('v_dashboard_today').select().maybeSingle();
      if (row != null) stats = DashboardStats.fromJson(row);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> loadProductionBatches() async {
    try {
      final rows = await _db
          .from('production_records')
          .select()
          .eq('is_disposed', false)  
          .order('recorded_at', ascending: false)
          .limit(100);
      productionBatches = (rows as List)
          .map((r) => ProductionBatch.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> recordProduction({
    required String productId, required String productName,
    required int qtyProduced, required int qtyWaste,
    required double productionCost,
    DateTime? expiryDate, 
    String batchType = 'fresh', 
  }) async {
    await _db.from('production_records').insert({
      'id':                const Uuid().v4(),
      'product_id':        productId,
      'product_name':      productName,
      'quantity_produced': qtyProduced,
      'waste_quantity':    qtyWaste,
      'production_cost':   productionCost,
      'recorded_by':       currentUser?.displayName ?? 'Staff',
      'notes':             '',
      'batch_type':        batchType,
      if (expiryDate != null) 'expiry_date': expiryDate.toIso8601String(),
    });
    
    await _db.rpc('adjust_stock', params: {
    'p_product_id': productId,
    'p_qty_change': qtyProduced - qtyWaste,
  });
    await loadProductionBatches();
    await loadProducts();
    if (currentUser?.isOwnerOrManager == true) await loadDashboard();
  }

  Future<void> updateBatchWaste({
    required String batchId,
    required int waste,
  }) async {
    final batch = productionBatches.firstWhere((b) => b.id == batchId);
    final wasteDiff = waste - batch.quantityWaste;

    await _db
        .from('production_records')
        .update({'waste_quantity': waste})
        .eq('id', batchId);

    if (wasteDiff != 0) {
    await _db.rpc('adjust_stock', params: {
      'p_product_id': batch.productId,
      'p_qty_change': -wasteDiff,
    });
  }

    await loadProductionBatches();
    if (currentUser?.isOwnerOrManager == true) await loadDashboard();
  }
  

  void addDiscountCode(String code, double percent) {
    discountCodes.add(DiscountCode(code: code.toUpperCase(), percent: percent));
    notifyListeners();
  }

  void removeDiscountCode(String code) {
    discountCodes.removeWhere((d) => d.code == code);
    notifyListeners();
  }

  void updateDiscountSettings(String code, double percent) {
    final idx = discountCodes.indexWhere((d) => d.code == code.toUpperCase());
    if (idx >= 0) {
      discountCodes[idx] = DiscountCode(code: code.toUpperCase(), percent: percent);
    } else {
      discountCodes.add(DiscountCode(code: code.toUpperCase(), percent: percent));
    }
    notifyListeners();
  }

  Future<List<BakeryUser>> fetchStaff() async {
    final ownerId = _db.auth.currentUser!.id;
    try {
      final rows = await _db
          .from('profiles')
          .select('id, full_name, is_active, pin')
          .eq('owner_id', ownerId)     
          .eq('role', 'cashier')  
          .neq('role', 'owner')   
          .order('full_name');
      return (rows as List).map((r) {
        final m = Map<String, dynamic>.from(r as Map<String, dynamic>);
        m['email'] = '';
        return BakeryUser.fromProfileJson(m);
      }).toList();
    } catch (e) {
      debugPrint('profiles select failed: $e');
    }
    return [];
  }

  Future<void> toggleStaffActive(String userId, bool active) async {
    await _db.from('profiles').update({'is_active': active}).eq('id', userId);
  }

  Future<void> addStaff(Map<String, dynamic> data) async {  
    await createStaffAccount(
      fullName: data['full_name'] as String,
      email:    data['email'] as String,
      password: data['password'] as String,
      role:     data['role'] as String? ?? 'cashier',
      pin:      data['pin'] as String?,
    );
  }

  /// Creates a staff login + profile through the `create-staff` Edge Function
  /// (supabase/functions/create-staff). Public sign-ups are disabled, so this
  /// is the only way to add staff; the function checks the caller is an
  /// owner/manager. Unlike auth.signUp, it never switches the current session.
  /// Throws an [Exception] whose message is safe to show to the user.
  Future<String> createStaffAccount({
    required String fullName,
    required String email,
    required String password,
    String role = 'cashier',
    String? pin,
  }) async {
    try {
      final res = await _db.functions.invoke(kCreateStaffFunction, body: {
        'full_name': fullName,
        'email':     email,
        'password':  password,
        'role':      role,
        if (pin != null && pin.isNotEmpty) 'pin': pin,
      });
      final id = (res.data is Map) ? res.data['id'] as String? : null;
      if (id == null) throw Exception('Could not create the staff account.');
      return id;
    } on FunctionException catch (e) {
      final details = e.details;
      final msg = details is Map && details['error'] != null
          ? details['error'].toString()
          : e.status == 404
              ? 'The create-staff function isn\'t deployed yet.'
              : 'Could not create the staff account (error ${e.status}).';
      throw Exception(msg);
    }
  }

  Future<void> updateStaffPin(String userId, String pin) async {
    await _db.from('profiles').update({'pin': pin}).eq('id', userId);
  }

  Future<void> updateStaffRole(String userId, String role) async {
    try {
      await _db.rpc('update_staff_role', params: {
        'p_user_id': userId,
        'p_role':    role,
      });
    } catch (e) {
      debugPrint('update_staff_role RPC failed: $e');
      await _db.from('profiles').update({'role': role}).eq('id', userId);
    }
  }
Future<void> deleteStaff(String userId) async {
  if (userId == _db.auth.currentUser?.id) {
    throw Exception('You cannot delete your own account.');
  }
  final profile = await _db
      .from('profiles')
      .select('role')
      .eq('id', userId)
      .maybeSingle();

  if (profile == null) throw Exception('Staff account not found.');
  if (profile['role'] == 'owner') throw Exception('Owner accounts cannot be deleted.');

  await _db.from('profiles').delete().eq('id', userId);
}
  
List<Map<String, dynamic>> batches = [];
List<Map<String, dynamic>> adjustmentLog = [];
bool loadingBatches = false;
bool loadingLog = false;

Future<void> loadBatches() async {
  loadingBatches = true; notifyListeners();
  try {
    final productIds = products.map((p) => p.id).toList();
    if (productIds.isEmpty) { 
      batches = []; 
      loadingBatches = false; 
      notifyListeners();
      return;
      }

    final rows = await _db
        .from('production_records')
        .select('id, product_id, product_name, quantity_produced, expiry_date, recorded_at, batch_number')
        .inFilter('product_id', productIds)
        .eq('is_disposed', false) 
        .order('recorded_at', ascending: false);

    batches = (rows as List).map((r) => <String, dynamic>{
      'id':          r['id'],
      'product_id':  r['product_id'],
      'quantity':    r['quantity_produced'],
      'date_made':   r['recorded_at'],
      'expiry_date': r['expiry_date'],
      'batch_number': r['batch_number'],
      'products': {
        'name':      r['product_name'],
        'image_url': null,
      },
    }).toList();
  } catch (e) {
    debugPrint('loadBatches error: $e');
  } finally {
    loadingBatches = false; notifyListeners();
  }
}

Future<void> autoExpireOldBatches() async {
  try {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    debugPrint('=== autoExpireOldBatches ===');
    debugPrint('Today: $today');
    debugPrint('Total batches loaded: ${productionBatches.length}');

    for (final b in productionBatches) {
          debugPrint('Batch: ${b.productName} | expiryDate raw: ${b.expiryDate} | waste: ${b.quantityWaste}/${b.quantityProduced}');
          if (b.expiryDate != null) {
            final expiryDay = DateTime(b.expiryDate!.year, b.expiryDate!.month, b.expiryDate!.day);
            debugPrint('  expiryDay: $expiryDay | isAfter today: ${expiryDay.isAfter(today)} | notFullyWasted: ${b.quantityWaste < b.quantityProduced}');
          }
        }
    // Find batches that are expired and not yet fully wasted
    final expiredBatches = productionBatches.where((b) {
      if (b.expiryDate == null) return false;
      final expiryDay = DateTime(b.expiryDate!.year, b.expiryDate!.month, b.expiryDate!.day);
      final isExpired = expiryDay.isBefore(today); 
      final notFullyWasted = b.quantityWaste < b.quantityProduced;
      return isExpired && notFullyWasted;
    }).toList();

    debugPrint('Expired batches to process: ${expiredBatches.length}');
    if (expiredBatches.isEmpty) return;

    for (final batch in expiredBatches) {
      final newWaste = batch.quantityProduced; 
      final wasteDiff = newWaste - batch.quantityWaste;

      if (wasteDiff <= 0) continue;

      await _db
          .from('production_records')
          .update({'waste_quantity': newWaste})
          .eq('id', batch.id);

      await _db.rpc('adjust_stock', params: {
        'p_product_id': batch.productId,
        'p_qty_change': -wasteDiff,
      });

      debugPrint('Auto-expired batch ${batch.id}: ${batch.productName} '
          '+$wasteDiff waste applied');
    }

    await loadProductionBatches();
    await loadProducts();
    if (currentUser?.isOwnerOrManager == true) await loadDashboard();

  } catch (e) {
    debugPrint('autoExpireOldBatches error: $e');
  }
}

Future<void> loadAdjustmentLog() async {
  loadingLog = true; notifyListeners();
  try {
    final productIds = products.map((p) => p.id).toList();

    final prodRows = productIds.isEmpty ? [] : await _db
        .from('production_records')
        .select('id, product_id, product_name, quantity_produced, waste_quantity, notes, recorded_by, recorded_at')
        .inFilter('product_id', productIds)  
        .order('recorded_at', ascending: false)
        .limit(150);

    final fromProduction = prodRows.map((r) => <String, dynamic>{
      'id':          r['id'],
      'product_id':  r['product_id'],
      'products':    {'name': r['product_name']},
      'profiles':    {'full_name': r['recorded_by']},
      'reason':      'restock',
      'qty_change':  (r['quantity_produced'] as int) - (r['waste_quantity'] as int),
      'notes':       r['notes'],
      'created_at':  r['recorded_at'],
    }).toList();

    
    final adjRows = await _db
        .from('product_stock_adjustments')
        .select('*, products(name), profiles!product_stock_adjustments_performed_by_fkey(full_name)')
        .eq('owner_id', _db.auth.currentUser!.id)
        .order('created_at', ascending: false)
        .limit(150);

    final fromAdjustments = (adjRows as List<dynamic>)
        .map((r) => Map<String, dynamic>.from(r as Map))
        .where((r) => r['reason'] != 'restock') // ✅ exclude rows that came from production RPC
        .toList();
    final combined = [...fromProduction, ...fromAdjustments];
    combined.sort((a, b) {
      final aDate = DateTime.tryParse(a['created_at'].toString()) ?? DateTime(2000);
      final bDate = DateTime.tryParse(b['created_at'].toString()) ?? DateTime(2000);
      return bDate.compareTo(aDate);
    });

    adjustmentLog = combined;
  } catch (e) {
    debugPrint('loadAdjustmentLog error: $e');
  } finally {
    loadingLog = false; notifyListeners();
  }
}

Future<bool> saveStockAdjustment({
  required String productId,
  required double qtyChange,
  required String reason,
  String? notes,
}) async {
  try {
    await _db.from('product_stock_adjustments').insert({
      'product_id':   productId,
      'performed_by': _db.auth.currentUser!.id,
      'owner_id':     _db.auth.currentUser!.id,
      'reason':       reason,
      'qty_change':   qtyChange,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    await Future.wait([loadProducts(), loadBatches(), loadAdjustmentLog()]);
    return true;
  } catch (e) {
    debugPrint('saveStockAdjustment ERROR: $e');
    errorMessage = 'Adjustment failed: $e';
    notifyListeners();
    return false;
  }
}

  List<MaterialCategory> categories    = [];
  List<RawMaterial>      materials     = [];
  bool                   loadingMats   = false;
  String?                materialsError;

  
  List<DailyReport>      dailyReports  = [];
  DailyReport?           todayReport;
  bool                   loadingReports = false;
  String?                reportsError;

  Future<void> loadCategories() async {
    try {
      final rows = await _db
          .from('material_categories')
          .select('id, name')
          .eq('owner_id', _db.auth.currentUser!.id)
          .order('name');
      categories = (rows as List)
          .map((r) => MaterialCategory.fromJson(r as Map<String, dynamic>))
          .toList();
      notifyListeners();
    } catch (e) {
      debugPrint('loadCategories error: $e');
    }
  }

  Future<void> addCategory(String name) async {
    await _db.from('material_categories').insert({
      'name':     name.trim(),
      'owner_id': _db.auth.currentUser!.id,
    });
    await loadCategories();
  }

  Future<bool> deleteCategory(String id, String name) async {
    try {
      await _db.from('material_categories').delete().eq('id', id);
      await loadCategories();
      return true;
    } catch (e) {
      debugPrint('deleteCategory error: $e');
      return false;
    }
  }

  
  Future<void> loadMaterials() async {
    loadingMats = true; materialsError = null; notifyListeners();
    try {
      final rows = await _db
          .from('raw_materials')
          .select(
              'id, name, unit, stock_qty, low_stock_level, expiry_date, '
              'material_categories(name), is_active, is_low_stock')
          .eq('is_active', true)
          .eq('owner_id', _db.auth.currentUser!.id)
          .order('name');
      materials = (rows as List)
          .map((r) => RawMaterial.fromJson(r as Map<String, dynamic>))
          .toList();
    } catch (e) {
      materialsError = 'Failed to load materials: $e';
      debugPrint('loadMaterials error: $e');
    } finally {
      loadingMats = false; notifyListeners();
    }
  }

  Future<bool> addMaterial(Map<String, dynamic> data) async {
    try {
      final catId = await _resolveCategoryId(data['category'] as String);
      await _db.from('raw_materials').insert({
        'name':            data['name'],
        'unit':            data['unit'],
        'category_id':     catId,
        'low_stock_level': data['lowStockLevel'],
        'stock_qty':       data['stock_qty'],
        'is_active':       true,
        'owner_id':        _db.auth.currentUser!.id,
         if (data['expiry_date'] != null) 'expiry_date': data['expiry_date'],
      });
      await loadMaterials();
      return true;
    } catch (e) {
        if (e.toString().contains('23505') || e.toString().contains('duplicate key')) {
          materialsError = 'A material with this name already exists.';
        } else {
          materialsError = 'Failed to add material: $e';
        }
        notifyListeners(); return false;
    }
  }

  Future<bool> updateMaterial(String id, Map<String, dynamic> data) async {
    try {
      final catId = await _resolveCategoryId(data['category'] as String);
      await _db.from('raw_materials').update({
        'name':            data['name'],
        'unit':            data['unit'],
        'category_id':     catId,
        'low_stock_level': data['lowStockLevel'],
        'stock_qty':       data['stock_qty'],
        'expiry_date':     data['expiry_date'],
      }).eq('id', id);
      await loadMaterials();
      return true;
    } catch (e) {
      materialsError = 'Failed to update material: $e';
      notifyListeners(); return false;
    }
  }

  Future<bool> archiveMaterial(String id) async {
    try {
      await _db.from('raw_materials')
          .update({'is_active': false}).eq('id', id);
      await loadMaterials();
      return true;
    } catch (e) {
      materialsError = 'Failed to remove material: $e';
      notifyListeners(); return false;
    }
  }

  
  Future<String> _resolveCategoryId(String name) async {
    final existing = await _db
        .from('material_categories')
        .select('id')
        .eq('name', name)
        .eq('owner_id', _db.auth.currentUser!.id)
        .maybeSingle();
    if (existing != null) return existing['id'] as String;

    try {
      final row = await _db.from('material_categories').insert({
        'name':     name,
        'owner_id': _db.auth.currentUser!.id,
      }).select('id').single();
      return row['id'] as String;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        
        final row = await _db
            .from('material_categories')
            .select('id')
            .eq('name', name)
            .single();
        return row['id'] as String;
      }
      rethrow;
    }
  }
Future<void> loadChatHistory(String reportDate) async {
  loadingChat = true; notifyListeners();
  try {
    final rows = await _db
        .from('ai_chat_history')
        .select('role, message')
        .eq('owner_id', _db.auth.currentUser!.id)
        .eq('report_date', reportDate)
        .order('created_at', ascending: true);

    chatHistory = (rows as List)
        .map((r) => {'role': r['role'] as String, 'text': r['message'] as String})
        .toList();
  } catch (e) {
    debugPrint('loadChatHistory error: $e');
  } finally {
    loadingChat = false; notifyListeners();
  }
}
  // Save a single message (call after user sends + after AI responds)
Future<void> saveChatMessage(String reportDate, String role, String message) async {
  try {
    await _db.from('ai_chat_history').insert({
      'owner_id':    _db.auth.currentUser!.id,
      'report_date': reportDate,
      'role':        role,
      'message':     message,
    });
  } catch (e) {
    debugPrint('saveChatMessage error: $e');
  }
}

Future<void> clearChatHistory(String reportDate) async {
  await _db
      .from('ai_chat_history')
      .delete()
      .eq('owner_id', _db.auth.currentUser!.id)
      .eq('report_date', reportDate);
  chatHistory = [];
  notifyListeners();
}
  Future<void> loadDailyReports() async {
    loadingReports = true; reportsError = null; notifyListeners();
    try {
      final userId = _db.auth.currentUser!.id;
      final rows = await _db
          .from('daily_reports')
          .select('*')
          .eq('owner_id', userId)
          .order('report_date', ascending: false);
      
      dailyReports = (rows as List)
          .map((r) => DailyReport.fromJson(r as Map<String, dynamic>))
          .toList();
      
      
      final today = DateTime.now();
      final todayStr = _formatDateISO(today);
      
      
      todayReport = null;
      for (final report in dailyReports) {
        if (report.reportDate == todayStr) {
          todayReport = report;
          break;
        }
      }
      
      notifyListeners();
    } catch (e) {
      reportsError = 'Failed to load reports: $e';
      debugPrint('loadDailyReports error: $e');
    } finally {
      loadingReports = false; notifyListeners();
    }
  }

  Future<bool> generateTodayReport() async {
    try {
      final today = DateTime.now();
      final todayStr = _formatDateISO(today);
      
      
      if (todayReport != null && todayReport!.reportDate == todayStr) {
        reportsError = 'Report already generated for today. Delete it to generate again.';
        notifyListeners();
        return false;
      }
      
      await loadProductionBatches();
      final todayFull = DateTime.now();
      
      final todayTransactionList = allTransactions
          .where((t) => t.transactedAt.day == todayFull.day &&
                       t.transactedAt.month == todayFull.month &&
                       t.transactedAt.year == todayFull.year)
          .toList();
      
      final todayTransactionItems = todayTransactionList
          .expand((t) => t.items)
          .toList();
      debugPrint('todayFull: $todayFull');
        for (final b in productionBatches.take(3)) {
          debugPrint('  batch producedAt: ${b.producedAt} | day:${b.producedAt.day} month:${b.producedAt.month} year:${b.producedAt.year}');
        }
      final todayBatches = productionBatches
          .where((b) => b.producedAt.day == todayFull.day &&
                        b.producedAt.month == todayFull.month &&
                        b.producedAt.year == todayFull.year)
          .toList();
      
      // DEBUG — add these prints before AnalysisHelper.generateDailyReport(...)
        debugPrint('=== REPORT DEBUG ===');
        debugPrint('allTransactions count: ${allTransactions.length}');
        debugPrint('todayTransactionList count: ${todayTransactionList.length}');
        debugPrint('todayTransactionItems count: ${todayTransactionItems.length}');
        debugPrint('productionBatches count: ${productionBatches.length}');
        debugPrint('todayBatches count: ${todayBatches.length}');
        debugPrint('products count: ${products.length}');
        debugPrint('materials count: ${materials.length}');

        for (final b in todayBatches) {
          debugPrint('  batch: ${b.productName} | produced: ${b.quantityProduced} | waste: ${b.quantityWaste} | net: ${b.netProduced} | producedAt: ${b.producedAt}');
        }

        for (final t in todayTransactionItems) {
          debugPrint('  txItem: ${t.productName} | qty: ${t.quantity} | productId: ${t.productId}');
        }
      final report = AnalysisHelper.generateDailyReport(
        products: products,
        todayTransactions: todayTransactionItems,
        todayFullTransactions: todayTransactionList,
        productionBatches: todayBatches,
        materials: materials,
      );
      
      
      final userId = _db.auth.currentUser!.id;
      await _db.from('daily_reports').insert({
        'id':            report.id,
        'owner_id':      userId,
        'report_date':   report.reportDate,
        'generated_at':  report.generatedAt.toUtc().toIso8601String(), 
        'data':          report.toJson(), 
      });
      
      
      todayReport = report;
      dailyReports.insert(0, report);
      reportsError = null;
      notifyListeners();
      return true;
      
    } catch (e) {
      reportsError = 'Failed to generate report: $e';
      debugPrint('generateTodayReport error: $e');
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteDailyReport(String reportId) async {
    try {
      await _db.from('daily_reports').delete().eq('id', reportId);
      
      dailyReports.removeWhere((r) => r.id == reportId);
      
      final today = DateTime.now();
      final todayStr = _formatDateISO(today);
      if (todayReport?.id == reportId && todayReport?.reportDate == todayStr) {
        todayReport = null;
      }
      
      reportsError = null;
      notifyListeners();
      return true;
      
    } catch (e) {
      reportsError = 'Failed to delete report: $e';
      debugPrint('deleteDailyReport error: $e');
      notifyListeners();
      return false;
    }
  }

  
  Future<bool> hasTodayReport() async {
    try {
      final today = DateTime.now();
      final todayStr = _formatDateISO(today);
      
      final rows = await _db
          .from('daily_reports')
          .select('id')
          .eq('owner_id', _db.auth.currentUser!.id)
          .eq('report_date', todayStr)
          .limit(1);
      
      return rows.isNotEmpty;
    } catch (e) {
      debugPrint('hasTodayReport error: $e');
      return false;
    }
  }

  String _formatDateISO(DateTime date) => 
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

