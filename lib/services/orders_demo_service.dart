import 'dart:async';

import '../models/cart_item.dart';
import '../models/delivery_address_details.dart';
import '../models/menu_item.dart';
import '../models/order.dart';
import '../models/order_payment_line.dart';
import 'admin_auth_service.dart';
import 'api_service.dart';
import 'offline/offline_tx_id.dart';
import 'platform_customer_crm.dart';
import 'super_admin_scope_service.dart';

/// Local/demo orders shown when Firebase is not configured.
class OrdersDemoService {
  OrdersDemoService._();

  static final _controller = StreamController<List<Order>>.broadcast();
  static List<Order> _orders = [];
  static var _initialized = false;
  static var isDemoData = false;
  static Timer? _pollTimer;
  static Timer? _simulationTimer;
  static Future<void>? _refreshInFlight;
  static String _ordersFingerprint = '';
  static final Map<String, OrderStatus> _statusInFlight = {};

  static Stream<List<Order>> watchOrders() {
    unawaited(_ensureInitialized());
    return Stream<List<Order>>.multi((listener) {
      if (_initialized) {
        listener.add(List.unmodifiable(_orders));
      }
      final sub = _controller.stream.listen(
        listener.add,
        onError: listener.addError,
      );
      listener
        ..onPause = sub.pause
        ..onResume = sub.resume
        ..onCancel = () async {
          await sub.cancel();
        };
    });
  }

  static bool get hasOrders => _orders.isNotEmpty;

  static List<Order> get loadedOrders => List<Order>.unmodifiable(_orders);

  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    _initialized = true;

    await _refreshFromApi();

    _pollTimer ??= Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_refreshFromApi());
    });
  }

  static Future<void> resumeRealtime() async {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_refreshFromApi());
    });
    await _refreshFromApi();
  }

  static Future<void> refreshFromApi() => _refreshFromApi();

  static String _fingerprint(List<Order> orders) {
    return orders
        .map(
          (order) =>
              '${order.id}:${order.status.name}:${order.assignedDriverId}:${order.deliveryStatus}:${order.statusTimeline.driverAssignedAt}:${order.statusTimeline.pickedUpAt}:${order.statusTimeline.onTheWayAt}:${order.cashierId}:${order.shiftId}:${order.totalPrice}:${order.paymentMethod}:${order.targetKitchenId}',
        )
        .join('|');
  }

  static Future<void> _refreshFromApi() {
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;
    final future = _loadOrdersFromApi().whenComplete(() {
      _refreshInFlight = null;
    });
    _refreshInFlight = future;
    return future;
  }

  static Future<void> _loadOrdersFromApi() async {
    try {
      final apiOrders = await ApiService.instance.fetchOrders();
      if (apiOrders.isEmpty) {
        final keepLocal = _orders
            .where(
              (order) =>
                  !order.id.startsWith('demo-') &&
                  DateTime.now().difference(order.createdAt) <
                      const Duration(minutes: 10),
            )
            .toList();
        _orders = keepLocal;
        isDemoData = false;
        _ordersFingerprint = _fingerprint(_orders);
        _emit();
        return;
      }

      final fingerprint = _fingerprint(apiOrders);
      if (fingerprint == _ordersFingerprint && !isDemoData) {
        return;
      }

      isDemoData = false;
      final apiIds = {for (final order in apiOrders) order.id};
      final unsynced = _orders
          .where(
            (order) =>
                !order.id.startsWith('demo-') &&
                !apiIds.contains(order.id) &&
                DateTime.now().difference(order.createdAt) <
                    const Duration(minutes: 10),
          )
          .toList();
      _orders = _overlayInFlightStatus([...unsynced, ...apiOrders]);
      _ordersFingerprint = _fingerprint(_orders);
      _emit();
      unawaited(_rememberPlatformCustomers(_orders));
    } catch (_) {}
  }

  static List<Order> _overlayInFlightStatus(List<Order> orders) {
    if (_statusInFlight.isEmpty) return orders;
    return orders.map((order) {
      final pending = _statusInFlight[order.id];
      if (pending == null || pending == order.status) return order;
      return order.copyWith(status: pending);
    }).toList();
  }

  static Future<void> _rememberPlatformCustomers(List<Order> orders) async {
    final restaurantId = SuperAdminScopeService.instance.effectiveRestaurantId.trim();
    if (restaurantId.isEmpty) return;
    await PlatformCustomerCrmStore.instance.ingestOrders(
      restaurantId: restaurantId,
      orders: orders,
    );
  }

  static void applyServerOrder(Order order) {
    _replaceOrder(order.id, order);
    unawaited(_rememberPlatformCustomers([order]));
  }

  static void _replaceOrder(String orderId, Order next) {
    final index = _orders.indexWhere((order) => order.id == orderId);
    if (index == -1) {
      _orders = [next, ..._orders];
    } else {
      _orders[index] = next;
    }
    _ordersFingerprint = _fingerprint(_orders);
    _emit();
  }

  /// Keeps a schedule edit on screen until the next successful save.
  static void replaceVisibleOrder(Order order) {
    _replaceOrder(order.id, order);
  }

  static Future<void> updateOrderStatus(
    String orderId,
    OrderStatus status, {
    String? shiftId,
    String? cashierId,
    String? cashierName,
    bool autoAccepted = false,
    String? acceptedBy,
    String? acceptedByName,
  }) async {
    await _ensureInitialized();

    final index = _orders.indexWhere((order) => order.id == orderId);
    if (index == -1) return;

    final previous = _orders[index];
    if (previous.isHeldByDriver &&
        status != previous.status &&
        !AdminAuthService.instance.isSuperAdmin) {
      throw Exception(Order.driverCustodyLockMessage);
    }
    final optimistic = previous.copyWith(
      status: status,
      shiftId: shiftId,
      cashierId: cashierId,
      cashierName: cashierName,
      acceptedBy: acceptedBy,
      acceptedByName: acceptedByName,
      statusTimeline: previous.statusTimeline.stampForOrderStatus(
        status,
        createdAt: previous.createdAt,
      ),
    );

    if (orderId.startsWith('demo-')) {
      _replaceOrder(orderId, optimistic);
      return;
    }

    _statusInFlight[orderId] = status;
    _replaceOrder(orderId, optimistic);

    try {
      final updated = await ApiService.instance.updateOrderStatus(
        orderId,
        status,
        shiftId: shiftId,
        cashierId: cashierId,
        cashierName: cashierName,
        autoAccepted: autoAccepted,
        acceptedBy: acceptedBy,
        acceptedByName: acceptedByName,
      );
      _statusInFlight.remove(orderId);
      if (updated != null) {
        _replaceOrder(orderId, updated);
      }
    } catch (error) {
      _statusInFlight.remove(orderId);
      _replaceOrder(orderId, previous);
      rethrow;
    }
  }

  static Future<void> registerOrder(Order order) async {
    _initialized = true;
    _pollTimer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      unawaited(_refreshFromApi());
    });

    if (!order.id.startsWith('demo-')) {
      _orders = [order, ..._orders.where((item) => item.id != order.id)];
      isDemoData = false;
    } else {
      _orders = [order, ..._orders];
    }
    _ordersFingerprint = _fingerprint(_orders);
    _emit();
  }

  static void _emit() {
    if (_controller.isClosed) return;
    _controller.add(List.unmodifiable(_orders));
  }

  static void _scheduleDemoSimulation() {
    _simulationTimer?.cancel();
    _simulationTimer = Timer(const Duration(seconds: 45), () {
      if (!isDemoData || _orders.any((order) => order.id == 'demo-live')) {
        return;
      }

      final now = DateTime.now();
      _orders = [
        Order(
          id: 'demo-live',
          customerName: 'عبدالله الرشيد',
          phone: '96599887766',
          address: 'السالمية، قطعة 12، شارع سالم المبارك',
          items: const [
            OrderLineItem(
              menuItemId: '1962105681',
              name: 'مينى بايتس كيندر',
              unitPrice: 7,
              quantity: 1,
              selectedOptions: [],
            ),
          ],
          totalPrice: 7,
          orderType: OrderType.delivery,
          status: OrderStatus.pending,
          createdAt: now,
          invoiceNumber: now.millisecondsSinceEpoch.toString().substring(5),
          paymentMethod: 'K-Net',
        ),
        ..._orders,
      ];
      _emit();
    });
  }

  static List<Order> _buildMockOrders(List<MenuItem> menuItems) {
    MenuItem pick(int index, String fallbackName, double fallbackPrice) {
      if (menuItems.isEmpty) {
        return MenuItem(
          id: index,
          categoryId: 1,
          categoryName: 'كوكيز',
          name: fallbackName,
          description: '',
          price: fallbackPrice,
          imageUrl: '',
          isAvailable: true,
        );
      }
      return menuItems[index % menuItems.length];
    }

    OrderLineItem line(MenuItem item, int qty) {
      return OrderLineItem(
        menuItemId: item.id.toString(),
        name: item.name,
        unitPrice: item.price,
        quantity: qty,
        selectedOptions: const [],
      );
    }

    final now = DateTime.now();
    final item1 = pick(0, 'مينى بايتس كيندر', 7);
    final item2 = pick(1, 'كوكيز شوكولاتة كيندر', 6.5);
    final item3 = pick(2, 'مولتن نوتيلا', 6.5);
    final lines1 = [line(item1, 1), line(item2, 2)];
    final lines2 = [line(item3, 2)];
    final total1 = lines1.fold<double>(0, (sum, item) => sum + item.lineTotal);
    final total2 = lines2.fold<double>(0, (sum, item) => sum + item.lineTotal);

    return [
      Order(
        id: 'demo-1',
        customerName: 'نورة المطيري',
        phone: '96555001122',
        address: 'الجابرية، قطعة 3، شارع 12',
        items: lines1,
        totalPrice: total1,
        orderType: OrderType.delivery,
        status: OrderStatus.pending,
        createdAt: now.subtract(const Duration(minutes: 8)),
        invoiceNumber: '874521',
        paymentMethod: 'كاش',
      ),
      Order(
        id: 'demo-2',
        customerName: 'محمد العنزي',
        phone: '96566778899',
        address: 'حولي، شارع تونس',
        items: lines2,
        totalPrice: total2,
        orderType: OrderType.delivery,
        status: OrderStatus.confirmed,
        createdAt: now.subtract(const Duration(minutes: 24)),
        invoiceNumber: '874498',
        paymentMethod: 'K-Net',
      ),
      Order(
        id: 'demo-3',
        customerName: 'فاطمة الشمري',
        phone: '96599112233',
        address: 'الفروانية، جليب الشيوخ',
        items: [line(pick(3, 'مينى بايتس ميكس', 5.2), 1)],
        totalPrice: pick(3, 'مينى بايتس ميكس', 5.2).price,
        orderType: OrderType.pickup,
        status: OrderStatus.preparing,
        createdAt: now.subtract(const Duration(hours: 1, minutes: 10)),
        invoiceNumber: '874450',
        paymentMethod: 'كاش',
      ),
      Order(
        id: 'demo-4',
        customerName: 'خالد السبيعي',
        phone: '96555443322',
        address: 'مشرف، قطعة 1',
        items: [line(pick(4, 'كوكيز نوتيلا', 6.5), 3)],
        totalPrice: pick(4, 'كوكيز نوتيلا', 6.5).price * 3,
        orderType: OrderType.delivery,
        status: OrderStatus.delivered,
        createdAt: now.subtract(const Duration(hours: 3)),
        invoiceNumber: '874401',
        paymentMethod: 'K-Net',
      ),
    ];
  }

  static Order orderFromCart({
    required List<CartItem> cartItems,
    required String customerName,
    required String phone,
    required String address,
    required String paymentMethod,
    List<OrderPaymentLine>? payments,
    required String invoiceNumber,
    double? deliveryFee,
    String? governorate,
    String? areaName,
    String? deliveryZoneId,
    DeliveryAddressDetails? addressDetails,
    String? orderSource,
    OrderType? orderType,
    String? externalOrderId,
    double? platformCommission,
    double? walletRedeemAmount,
    double? subtotal,
    double? discountAmount,
    String? offerId,
    String? offerTitle,
    String? spinClaimId,
    String? targetKitchenId,
    String? targetKitchenName,
    String? id,
    String? shiftId,
    String? cashierId,
    String? cashierName,
    String? tableId,
    OrderStatus initialStatus = OrderStatus.pending,
    bool createdFromPos = false,
    DateTime? deliveryDate,
    DateTime? targetDeliveryTime,
    int? prepTimeMinutes,
    int? routeTimeMinutes,
    int? cashierBufferMinutes,
    DateTime? autoReleaseTime,
    String? paymentStatus,
    String? heldShiftId,
    DateTime? paidAt,
  }) {
    final items = cartItems.map(OrderLineItem.fromCartItem).toList();
    final charged = cartItems.fold<double>(
      0,
      (sum, item) => sum + item.totalPrice,
    );
    final listed = cartItems.fold<double>(
      0,
      (sum, item) => sum + item.listedTotalPrice,
    );
    final fee = deliveryFee ?? 0;
    final discount =
        discountAmount ?? ((listed > charged) ? listed - charged : 0);
    final resolvedOfferId =
        offerId ??
        cartItems
            .map((item) => item.offerId)
            .whereType<String>()
            .where((id) => id.isNotEmpty)
            .fold<String?>(null, (prev, id) => prev ?? id);
    final netSubtotal = (subtotal ?? charged);

    final localId = (id != null && id.trim().isNotEmpty)
        ? id.trim()
        : generateOfflineTxId();
    return Order(
      id: localId,
      offlineTxId: localId,
      customerName: customerName,
      phone: phone,
      address: address,
      items: items,
      subtotal: listed > 0 ? listed : netSubtotal,
      deliveryFee: deliveryFee,
      discountAmount: discount > 0 ? discount : null,
      offerId: resolvedOfferId,
      offerTitle: offerTitle,
      spinClaimId: spinClaimId,
      totalPrice: netSubtotal + fee,
      orderType: orderType ?? OrderType.delivery,
      status: initialStatus,
      createdAt: DateTime.now(),
      invoiceNumber: invoiceNumber,
      paymentMethod: paymentMethod,
      payments: payments,
      governorate: governorate,
      areaName: areaName,
      deliveryZoneId: deliveryZoneId,
      addressDetails: addressDetails ?? const DeliveryAddressDetails(),
      orderSource: orderSource,
      createdFromPos: createdFromPos,
      walletRedeemAmount: walletRedeemAmount,
      externalOrderId: externalOrderId,
      platformCommission: platformCommission,
      targetKitchenId: targetKitchenId,
      targetKitchenName: targetKitchenName,
      shiftId: shiftId,
      cashierId: cashierId,
      cashierName: cashierName,
      tableId: tableId,
      deliveryDate: deliveryDate,
      targetDeliveryTime: targetDeliveryTime,
      prepTimeMinutes: prepTimeMinutes,
      routeTimeMinutes: routeTimeMinutes,
      cashierBufferMinutes: cashierBufferMinutes,
      autoReleaseTime: autoReleaseTime,
      paymentStatus: paymentStatus,
      heldShiftId: heldShiftId,
      paidAt: paidAt,
    );
  }
}
