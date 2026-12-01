import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/cashier_shift_expense.dart';
import 'api_service.dart';
import 'admin_auth_service.dart';
import 'super_admin_scope_service.dart';

/// Polls pending cashier drawer expenses for manager alerts.
class CashierDrawerExpenseMonitorService extends ChangeNotifier {
  CashierDrawerExpenseMonitorService._();

  static final CashierDrawerExpenseMonitorService instance =
      CashierDrawerExpenseMonitorService._();

  List<CashierShiftExpense> pending = const [];
  List<CashierExpenseCategory> categories = const [];
  var _running = false;
  var _bootstrapped = false;
  Timer? _timer;

  void Function(CashierShiftExpense expense)? onNewPendingExpense;

  bool get isRunning => _running;
  int get pendingCount => pending.length;

  Future<void> start() async {
    if (_running) return;
    if (!_canMonitor()) return;
    _running = true;
    await refresh();
    _timer ??= Timer.periodic(const Duration(seconds: 18), (_) => refresh());
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
    _bootstrapped = false;
    pending = const [];
    categories = const [];
    notifyListeners();
  }

  bool _canMonitor() {
    if (AdminAuthService.instance.isCashier ||
        AdminAuthService.instance.isKitchen ||
        AdminAuthService.instance.isDriver) {
      return false;
    }
    if (AdminAuthService.instance.isRestaurantAdmin) return true;
    if (AdminAuthService.instance.isSuperAdmin) {
      return SuperAdminScopeService.instance.hasEffectiveRestaurant;
    }
    return false;
  }

  Future<void> refresh() async {
    if (!_running && !_canMonitor()) return;
    try {
      final data = await ApiService.instance.fetchPendingCashierExpenseApprovals();
      final prevIds = pending.map((row) => row.id).toSet();
      if (_bootstrapped) {
        for (final row in data.expenses) {
          if (!prevIds.contains(row.id)) {
            onNewPendingExpense?.call(row);
          }
        }
      } else {
        _bootstrapped = true;
      }
      pending = data.expenses;
      categories = data.categories;
      notifyListeners();
    } catch (error) {
      if (kDebugMode) {
        debugPrint('CashierDrawerExpenseMonitorService: $error');
      }
    }
  }
}