import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_strings.dart';
import '../../../models/pos_role.dart';
import '../../../models/shift_session.dart';
import '../../../models/staff_user.dart';
import '../../../services/admin_auth_service.dart';
import '../../../services/admin_order_focus_service.dart';
import '../../../services/admin_order_monitor_service.dart';
import '../../../services/incoming_order_auto_accept_service.dart';
import '../../../services/offline/pos_sync_service.dart';
import '../../../services/pos_operations_service.dart';
import '../../../services/pos_print_user_feedback.dart';
import '../../../services/pos_security_service.dart';
import '../admin_corner_toast.dart';
import '../../../services/api_service.dart';
import '../../../services/dining_tables_service.dart';
import '../../../services/restaurant_settings_service.dart';
import '../../../utils/admin_route_nav.dart';
import '../../language_toggle_button.dart';
import '../admin_pos_panel.dart';
import 'pos_close_shift_dialog.dart';
import 'pos_drawer_expenses_page.dart';
import 'pos_layout.dart';
import 'pos_approvals_page.dart';
import 'pos_kitchen_void_liabilities_page.dart';
import 'pos_menu_catalog.dart';
import 'pos_menu_page.dart';
import 'pos_driver_handoff_page.dart';
import 'pos_online_orders_page.dart';
import 'pos_reports_page.dart';
import 'pos_staff_empty_state.dart';
import 'pos_staff_page.dart';
import 'pos_void_orders_page.dart';
import 'pos_dine_in_page.dart';
import 'pos_pending_orders_page.dart';
import 'pos_previous_orders_page.dart';
import '../../../models/order.dart';
import 'pos_in_page_overlay.dart';
import 'pos_printer_settings_dialog.dart';

class PosShiftShell extends StatefulWidget {
  const PosShiftShell({
    super.key,
    this.onOrderSubmitted,
    this.onOpenMenu,
    this.onLogout,
    this.restaurantId,
    this.initialRoute = PosRoute.home,
    this.tableManagementEnabled = false,
  });

  final VoidCallback? onOrderSubmitted;
  final VoidCallback? onOpenMenu;
  final VoidCallback? onLogout;
  final String? restaurantId;
  final PosRoute initialRoute;
  final bool tableManagementEnabled;

  @override
  State<PosShiftShell> createState() => _PosShiftShellState();
}

class _PosShiftShellState extends State<PosShiftShell> {
  final _restaurantController = TextEditingController();
  final _cashierNameController = TextEditingController();
  final _pinController = TextEditingController();
  final _openingFloatController = TextEditingController(text: '0');

  var _loading = true;
  var _openingShift = false;
  var _error = '';
  ShiftSession? _shift;
  List<StaffUser> _staff = const [];
  var _selectedRoute = PosRoute.home;
  var _tableManagementEnabled = false;
  var _homeSheet = _PosHomeSheet.none;
  Order? _resumeHeldPickup;
  String? _focusDineInTableId;

  @override
  void initState() {
    super.initState();
    _selectedRoute = widget.initialRoute;
    final restaurantName = AdminAuthService.instance.restaurantName;
    if (restaurantName != null && restaurantName.trim().isNotEmpty) {
      _restaurantController.text = restaurantName.trim();
    }
    _bootstrap();
    AdminOrderFocusService.instance.addListener(_onOrderFocusChanged);
    IncomingOrderAutoAcceptService.instance.shiftReadinessWarning.addListener(
      _onShiftReadinessWarning,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _onOrderFocusChanged());
    PosPrintUserFeedback.onMessage = (message, {isError = false}) {
      if (!mounted) return;
      if (isError) {
        AdminCornerToast.error(context, message);
      } else {
        AdminCornerToast.success(context, message);
      }
    };
  }

  static bool _posUrlControlsRoute() {
    if (!kIsWeb) return false;
    final path = Uri.base.path.replaceAll(RegExp(r'/+$'), '');
    if (path.isEmpty) return false;
    return path == PosRoute.home.path ||
        path.startsWith('${PosRoute.home.path}/');
  }

  Future<void> _applyTableFeatureFromTablesApi() async {
    try {
      final decoded = await ApiService.instance.getJson(
        '/tables',
        restaurantId: widget.restaurantId,
        scopeRestaurant: true,
      );
      final fromApi =
          DiningTablesService.tableManagementEnabledInPayload(decoded);
      if (fromApi != true || !mounted) return;
      setState(() => _tableManagementEnabled = true);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant PosShiftShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final tableChanged =
        oldWidget.tableManagementEnabled != widget.tableManagementEnabled;
    final restaurantChanged = oldWidget.restaurantId != widget.restaurantId;
    if (_posUrlControlsRoute()) {
      final routeFromUrl = readPosRouteFromLocation();
      if (routeFromUrl != _selectedRoute) {
        setState(() => _selectedRoute = routeFromUrl);
      }
    }
    if (tableChanged || restaurantChanged) {
      final merged = widget.tableManagementEnabled || _tableManagementEnabled;
      setState(() {
        _tableManagementEnabled = merged;
        if (!_tableManagementEnabled && _selectedRoute == PosRoute.dineIn) {
          _selectedRoute = PosRoute.home;
        }
      });
      if (!merged) {
        unawaited(_applyTableFeatureFromTablesApi());
      }
    }
  }

  @override
  void dispose() {
    AdminOrderFocusService.instance.removeListener(_onOrderFocusChanged);
    IncomingOrderAutoAcceptService.instance.shiftReadinessWarning
        .removeListener(_onShiftReadinessWarning);
    _restaurantController.dispose();
    _cashierNameController.dispose();
    _pinController.dispose();
    _openingFloatController.dispose();
    PosSecurityService.instance.dispose();
    if (PosPrintUserFeedback.onMessage != null) {
      PosPrintUserFeedback.onMessage = null;
    }
    super.dispose();
  }

  Future<void> _refreshStaff() async {
    if (AdminAuthService.instance.isCashier) return;
    try {
      _staff = await loadPosStaffUsers();
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      if (AdminAuthService.instance.isCashier) {
        await PosOperationsService.instance.restoreCashierSessionIfNeeded();
      }

      final settings = await RestaurantSettingsService.instance.load(
        restaurantId: widget.restaurantId,
      );
      _tableManagementEnabled =
          widget.tableManagementEnabled || settings.tableManagementEnabled;
      if (!_tableManagementEnabled) {
        await _applyTableFeatureFromTablesApi();
      }
      PosSecurityService.instance.configure(
        autoLockMinutes: settings.posAutoLockMinutes,
        onLockChanged: () {
          if (mounted) setState(() {});
        },
      );

      if (!AdminAuthService.instance.isCashier) {
        _staff = await loadPosStaffUsers();
      }

      final cashier = PosOperationsService.instance.cashierSession;
      try {
        _shift = await PosOperationsService.instance.fetchCurrentShift(
          cashierId: cashier?.staff.id,
        );
      } catch (_) {
        _shift = await PosSyncService.instance.loadCachedShift();
      }
      if (_shift != null) {
        unawaited(PosSyncService.instance.cacheShift(_shift!));
      }
      unawaited(PosSyncService.instance.start());
      unawaited(AdminOrderMonitorService.instance.start());
    } catch (error) {
      _shift ??= await PosSyncService.instance.loadCachedShift();
      if (_shift == null) {
        _error = error.toString().replaceFirst('Exception: ', '');
      }
      unawaited(PosSyncService.instance.start());
    } finally {
      if (mounted) {
        if (!_tableManagementEnabled) {
          unawaited(_applyTableFeatureFromTablesApi());
        }
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _loginCashier() async {
    final s = AppStrings.read(context);
    final restaurantName = _restaurantController.text.trim();
    final cashierName = _cashierNameController.text.trim();
    final password = _pinController.text.trim();

    if (restaurantName.isEmpty) {
      setState(
        () => _error = s.tr('أدخل اسم المطعم', 'Enter the restaurant name'),
      );
      return;
    }
    if (cashierName.isEmpty) {
      setState(
        () => _error = s.tr('أدخل اسم الكاشير', 'Enter the cashier name'),
      );
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = s.tr('أدخل كلمة المرور', 'Enter the password'));
      return;
    }

    setState(() {
      _loading = true;
      _error = '';
    });

    try {
      await PosOperationsService.instance.loginWithPin(
        password,
        cashierName: cashierName,
        restaurantName: restaurantName,
      );
      final cashier = PosOperationsService.instance.cashierSession;
      _shift = await PosOperationsService.instance.fetchCurrentShift(
        cashierId: cashier?.staff.id,
      );
      if (_shift != null) {
        unawaited(PosSyncService.instance.cacheShift(_shift!));
      }
      unawaited(PosSyncService.instance.start());
      _pinController.clear();
    } catch (error) {
      _error = error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openShift() async {
    final cashier = PosOperationsService.instance.cashierSession;
    if (cashier == null) return;

    setState(() => _openingShift = true);
    try {
      final openingFloat =
          double.tryParse(_openingFloatController.text.trim()) ?? 0;
      _shift = await PosOperationsService.instance.openShift(
        cashierId: cashier.staff.id,
        cashierName: cashier.staff.name,
        roleId: cashier.roleId.isNotEmpty
            ? cashier.roleId
            : cashier.staff.roleId,
        openingFloat: openingFloat,
      );
      unawaited(PosSyncService.instance.cacheShift(_shift!));
      setState(() => _selectedRoute = PosRoute.home);
    } catch (error) {
      _error = error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _openingShift = false);
    }
  }

  Future<void> _closeShift() async {
    if (_shift == null) return;
    final closed = await showPosCloseShiftDialog(context, shift: _shift!);
    if (closed == null || !mounted) return;
    await showShiftSummaryDialog(context, closed);
    setState(() {
      _shift = null;
      _selectedRoute = PosRoute.home;
    });
  }

  Future<void> _unlock() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) return;
    try {
      await PosOperationsService.instance.loginWithPin(pin);
      PosSecurityService.instance.unlock();
      _pinController.clear();
      setState(() {});
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _onUserActivity() {
    PosSecurityService.instance.registerActivity();
  }

  void _onShiftReadinessWarning() {
    final orderId =
        IncomingOrderAutoAcceptService.instance.shiftReadinessWarning.value;
    if (orderId == null || orderId.isEmpty || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            content: Text(
              s.tr(
                'وصل طلب جديد ($orderId)، لكن لا توجد وردية كاشير مفتوحة. افتح وردية لتفعيل القبول والطباعة.',
                'New order ($orderId) arrived, but no cashier shift is open. Open a shift to enable acceptance and printing.',
              ),
            ),
            action: SnackBarAction(
              label: s.tr('فتح وردية', 'Open shift'),
              onPressed: () {
                if (mounted) {
                  setState(() {
                    _selectedRoute = PosRoute.home;
                    _homeSheet = _PosHomeSheet.none;
                  });
                }
              },
            ),
          ),
        );
    });
  }

  void _onRouteSelected(PosRoute route) {
    if (route == PosRoute.dineIn && !_tableManagementEnabled) {
      return;
    }
    setState(() {
      _selectedRoute = route;
      _homeSheet = _PosHomeSheet.none;
    });
  }

  void _onOrderFocusChanged() {
    final ref = AdminOrderFocusService.instance.pendingOrderRef;
    if (ref == null || ref.isEmpty) return;
    if (_selectedRoute == PosRoute.orders) return;
    if (!mounted) return;
    if (_selectedRoute == PosRoute.home) {
      setState(() => _homeSheet = _PosHomeSheet.orders);
      return;
    }
    setState(() => _selectedRoute = PosRoute.orders);
  }

  void _openDineInTables() {
    if (!_tableManagementEnabled) {
      unawaited(
        _applyTableFeatureFromTablesApi().then((_) {
          if (!mounted || !_tableManagementEnabled) return;
          _openDineInTables();
        }),
      );
      return;
    }
    if (_shift == null || !_shift!.isOpen) {
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'افتح وردية الكاشير أولاً لاستخدام الطاولات.',
              'Open a cashier shift first to use tables.',
            ),
          ),
        ),
      );
      return;
    }
    navigateToAdminPath(PosRoute.dineIn.path);
    setState(() {
      _selectedRoute = PosRoute.dineIn;
      _homeSheet = _PosHomeSheet.none;
    });
  }

  void _openPendingPickup() {
    setState(() {
      _selectedRoute = PosRoute.pendingPickup;
      _homeSheet = _PosHomeSheet.none;
    });
    navigateToAdminPath(PosRoute.pendingPickup.path);
  }

  void _resumeHeldPickupForSettlement(Order order) {
    setState(() {
      _resumeHeldPickup = order;
      _selectedRoute = PosRoute.home;
      _homeSheet = _PosHomeSheet.none;
    });
    navigateToAdminPath(PosRoute.home.path);
  }

  void _resumeDineInForSettlement(Order order) {
    final tableId = order.tableId?.trim();
    if (tableId == null || tableId.isEmpty) {
      _openDineInTables();
      return;
    }
    setState(() {
      _focusDineInTableId = tableId;
      _selectedRoute = PosRoute.dineIn;
      _homeSheet = _PosHomeSheet.none;
    });
    navigateToAdminPath(PosRoute.dineIn.path);
  }

  void _clearFocusDineInTable() {
    if (_focusDineInTableId == null) return;
    setState(() => _focusDineInTableId = null);
  }

  void _clearResumeHeldPickup() {
    if (_resumeHeldPickup == null) return;
    setState(() => _resumeHeldPickup = null);
  }

  void _openHomeSheet(_PosHomeSheet sheet) {
    setState(() {
      _selectedRoute = PosRoute.home;
      _homeSheet = sheet;
    });
  }

  void _closeHomeSheet() {
    if (_homeSheet == _PosHomeSheet.none) return;
    setState(() => _homeSheet = _PosHomeSheet.none);
  }

  Widget _buildRouteContent() {
    if (_shift == null || !_shift!.isOpen) {
      final cashier = PosOperationsService.instance.cashierSession;
      return cashier == null
          ? _buildCashierLogin()
          : _buildOpenShiftScreen(cashier.staff.name);
    }

    final overlay = switch (_selectedRoute) {
      PosRoute.home => null,
      PosRoute.orders => PosOnlineOrdersPage(
        tableManagementEnabled: _tableManagementEnabled,
      ),
      PosRoute.handoff => const PosDriverHandoffPage(),
      PosRoute.reports => const PosReportsPage(),
      PosRoute.voidOrders => const PosVoidOrdersPage(),
      PosRoute.staff => const PosStaffPage(),
      PosRoute.menu => const PosMenuPage(),
      PosRoute.approvals => const PosApprovalsPage(),
      PosRoute.kitchenVoidLiabilities => const PosKitchenVoidLiabilitiesPage(),
      PosRoute.drawerExpenses => _shift == null
          ? const Center(child: Text('افتح وردية أولاً'))
          : PosDrawerExpensesPage(shift: _shift!),
      PosRoute.dineIn => ColoredBox(
        color: const Color(0xFFF4F6F8),
        child: PosDineInPage(
          restaurantId: widget.restaurantId,
          initialTableId: _focusDineInTableId,
          onOrderSubmitted: () {
            _clearFocusDineInTable();
            widget.onOrderSubmitted?.call();
          },
        ),
      ),
      PosRoute.pendingPickup => PosPendingOrdersPage(
        tableManagementEnabled: _tableManagementEnabled,
        onResumePickup: _resumeHeldPickupForSettlement,
        onResumeDineIn: _resumeDineInForSettlement,
      ),
      PosRoute.previousOrders => const PosPreviousOrdersPage(),
      PosRoute.shiftClose => _buildShiftClosePlaceholder(),
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        if (_selectedRoute == PosRoute.home) _buildPosHome(),
        ?overlay,
      ],
    );
  }

  Widget _buildPosHome() {
    final s = AppStrings.of(context);
    final shift = _shift!;
    final shiftLabel = '${s.tr('وردية', 'Shift')}: ${shift.cashierName}';
    return Stack(
      fit: StackFit.expand,
      children: [
        AdminPosPanel(
          key: ValueKey(
            'pos-home-panel-${_resumeHeldPickup?.id ?? 'default'}',
          ),
          restaurantId: widget.restaurantId,
          onOrderSubmitted: widget.onOrderSubmitted,
          onOpenMenu: widget.onOpenMenu,
          onLogout: widget.onLogout,
          onOpenTables: _openDineInTables,
          onOpenPendingPickup: _openPendingPickup,
          onOpenDriverHandoff: () => _openHomeSheet(_PosHomeSheet.handoff),
          onOpenOnlineOrders: () => _openHomeSheet(_PosHomeSheet.orders),
          resumeHeldPickup: _resumeHeldPickup,
          onHeldPickupCleared: _clearResumeHeldPickup,
          tableManagementEnabled: _tableManagementEnabled,
          shiftLabel: shiftLabel,
        ),
        if (_homeSheet == _PosHomeSheet.handoff)
          PosInPageOverlay(
            visible: true,
            title: s.tr('استلام من السائق', 'Driver handoff'),
            onClose: _closeHomeSheet,
            child: const PosDriverHandoffPage(
              key: ValueKey('pos-warm-handoff'),
              showPageHeader: false,
            ),
          ),
        if (_homeSheet == _PosHomeSheet.orders)
          PosInPageOverlay(
            visible: true,
            title: s.tr('طلبات الموقع', 'Online orders'),
            onClose: _closeHomeSheet,
            child: PosOnlineOrdersPage(
              key: const ValueKey('pos-warm-orders'),
              showPageHeader: false,
              tableManagementEnabled: _tableManagementEnabled,
            ),
          ),
      ],
    );
  }

  Widget _buildShiftClosePlaceholder() {
    final s = AppStrings.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_clock, size: 48, color: Color(0xFF6B1124)),
            const SizedBox(height: 12),
            Text(
              s.tr('إغلاق الوردية', 'Close shift'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _shift == null || !_shift!.isOpen
                  ? s.tr(
                      'لا توجد وردية مفتوحة حالياً.',
                      'There is no open shift.',
                    )
                  : s.tr(
                      'اضغط الزر أدناه لإغلاق الوردية الحالية.',
                      'Use the button below to close the current shift.',
                    ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (_shift != null && _shift!.isOpen)
              FilledButton.icon(
                onPressed: _closeShift,
                icon: const Icon(Icons.lock_clock),
                label: Text(s.tr('إغلاق الوردية الآن', 'Close shift now')),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF6B1124)),
      );
    }

    if (!PosOperationsService.instance.allows(PosPermissionKeys.posAccess) &&
        !PosOperationsService.instance.allows(
          PosPermissionKeys.processOrders,
        ) &&
        !AdminAuthService.instance.isCashier) {
      return _buildPermissionDenied(
        s.tr(
          'لا تملك صلاحية الوصول لشاشة POS.',
          'You do not have permission to access POS.',
        ),
      );
    }

    final cashier = PosOperationsService.instance.cashierSession;
    if (cashier == null) {
      return _buildCashierLogin();
    }

    final content = Listener(
      onPointerDown: (_) => _onUserActivity(),
      child: Stack(
        children: [
          _buildRouteContent(),
          if (PosSecurityService.instance.isLocked &&
              _selectedRoute == PosRoute.home &&
              _shift != null &&
              _shift!.isOpen)
            _buildLockOverlay(),
        ],
      ),
    );

    return PosLayout(
      selectedRoute: _selectedRoute,
      onRouteSelected: _onRouteSelected,
      onShiftCloseRequested: _closeShift,
      onPrinterSettings: () => showPosPrinterSettingsDialog(context),
      onLogout: widget.onLogout,
      showSidebar: true,
      tableManagementEnabled: _tableManagementEnabled,
      child: content,
    );
  }

  Widget _buildCashierLogin() {
    final s = AppStrings.of(context);
    final isCashierJwt = AdminAuthService.instance.isCashier;
    final canContinueAsAdmin =
        !isCashierJwt &&
        (AdminAuthService.instance.isRestaurantAdmin ||
            AdminAuthService.instance.isSuperAdmin);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: LanguageToggleButton(
                    foregroundColor: const Color(0xFF6B1124),
                  ),
                ),
                Text(
                  s.tr('تسجيل دخول الكاشير', 'Cashier Sign In'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr(
                    'أدخل اسم المطعم واسم الكاشير وكلمة المرور لبدء جلسة POS',
                    'Enter the restaurant, cashier name, and password to start POS.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                if (!isCashierJwt && _staff.isEmpty) ...[
                  PosStaffEmptyState(onStaffAdded: _refreshStaff),
                  const SizedBox(height: 16),
                ],
                TextField(
                  controller: _restaurantController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: s.tr('اسم المطعم', 'Restaurant name'),
                    hintText: s.tr(
                      'مثال: Molton Cookies أو molton-cookies',
                      'Example: Molton Cookies or molton-cookies',
                    ),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.storefront_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _cashierNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: s.tr('اسم الكاشير', 'Cashier name'),
                    hintText: s.tr('مثال: أحمد', 'Example: Ahmed'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pinController,
                  obscureText: true,
                  keyboardType: TextInputType.visiblePassword,
                  decoration: InputDecoration(
                    labelText: s.tr('كلمة المرور', 'Password'),
                    hintText: s.tr('رمز PIN الخاص بالكاشير', 'Cashier PIN'),
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.lock_outline),
                    errorText: _error.isEmpty ? null : _error,
                  ),
                  onSubmitted: (_) => _loginCashier(),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _loading ? null : _loginCashier,
                  child: Text(s.tr('دخول', 'Sign in')),
                ),
                if (canContinueAsAdmin) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await PosOperationsService.instance
                          .bootstrapAdminCashier();
                      setState(() {});
                    },
                    child: Text(
                      s.tr(
                        'متابعة كمدير (بدون كاشير)',
                        'Continue as manager (without cashier)',
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOpenShiftScreen(String cashierName) {
    final s = AppStrings.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${s.tr('فتح وردية', 'Open shift')} — $cashierName',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _openingFloatController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: s.tr(
                      'رصيد افتتاح الدرج (د.ك)',
                      'Opening cash drawer balance (KWD)',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_error, style: TextStyle(color: Colors.red.shade700)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _openingShift ? null : _openShift,
                  child: _openingShift
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(s.tr('فتح الوردية', 'Open shift')),
                ),
                if (widget.onLogout != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: widget.onLogout,
                    icon: const Icon(Icons.logout),
                    label: Text(s.tr('تسجيل الخروج', 'Log out')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLockOverlay() {
    final s = AppStrings.of(context);
    return Container(
      color: Colors.black.withValues(alpha: 0.82),
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.lock_outline,
                  size: 48,
                  color: Color(0xFF6B1124),
                ),
                const SizedBox(height: 12),
                Text(
                  s.tr('الشاشة مقفلة', 'Screen locked'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr('أدخل رمز PIN للمتابعة', 'Enter PIN to continue'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _pinController,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: s.tr('رمز PIN', 'PIN'),
                    border: const OutlineInputBorder(),
                    errorText: _error.isEmpty ? null : _error,
                  ),
                  onSubmitted: (_) => _unlock(),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _unlock,
                  child: Text(s.tr('فتح القفل', 'Unlock')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionDenied(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 56, color: Colors.grey.shade500),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

enum _PosHomeSheet { none, handoff, orders }

PosRoute readPosRouteFromLocation() {
  if (!kIsWeb) return PosRoute.home;
  final path = Uri.base.path.replaceAll(RegExp(r'/+$'), '');
  return PosRoute.fromPath(path.isEmpty ? '/admin/pos' : path);
}
