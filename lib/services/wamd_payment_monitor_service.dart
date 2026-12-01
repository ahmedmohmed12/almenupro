import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/wamd_payment.dart';
import 'admin_auth_service.dart';
import 'api_service.dart';
import 'super_admin_scope_service.dart';

/// Polls pending Wamd payments for manager alerts.
class WamdPaymentMonitorService extends ChangeNotifier {
  WamdPaymentMonitorService._();

  static final WamdPaymentMonitorService instance = WamdPaymentMonitorService._();

  List<WamdPayment> pending = const [];
  var _running = false;
  var _bootstrapped = false;
  Timer? _timer;

  void Function(WamdPayment payment)? onNewPendingPayment;

  bool get isRunning => _running;
  int get pendingCount => pending.length;

  Future<void> start() async {
    if (_running) return;
    if (!_canMonitor()) return;
    _running = true;
    await refresh();
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) => refresh());
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
    _bootstrapped = false;
    pending = const [];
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
      final rows = await ApiService.instance.fetchPendingWamdApprovals();
      final prevIds = pending.map((row) => row.id).toSet();
      if (_bootstrapped) {
        for (final row in rows) {
          if (!prevIds.contains(row.id)) {
            onNewPendingPayment?.call(row);
          }
        }
      } else {
        _bootstrapped = true;
      }
      pending = rows;
      notifyListeners();
    } catch (error) {
      if (kDebugMode) {
        debugPrint('WamdPaymentMonitorService: $error');
      }
    }
  }
}