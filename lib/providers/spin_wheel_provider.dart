import 'package:flutter/foundation.dart';

import '../models/spin_wheel.dart';
import '../services/api_service.dart';

class SpinWheelProvider extends ChangeNotifier {
  SpinWheelPublicConfig? _config;
  bool _loadingConfig = false;
  bool _flowComplete = false;
  bool _spinning = false;
  String? _sessionToken;
  SpinWheelClaim? _pendingClaim;
  SpinWheelClaim? _activeClaim;
  String? _boundRestaurantId;
  String? _error;

  SpinWheelPublicConfig? get config => _config;
  bool get loadingConfig => _loadingConfig;
  bool get flowComplete => _flowComplete;
  bool get spinning => _spinning;
  SpinWheelClaim? get pendingClaim => _pendingClaim;
  SpinWheelClaim? get activeClaim => _activeClaim;
  String? get error => _error;

  bool get shouldShowOverlay {
    if (_flowComplete) return false;
    final cfg = _config;
    if (cfg == null || !cfg.isEnabled) return false;
    if (cfg.segments.isEmpty) return false;
    return true;
  }

  Future<void> loadConfig(String restaurantId) async {
    if (restaurantId.isEmpty) return;
    if (_boundRestaurantId != null && _boundRestaurantId != restaurantId) {
      _resetSessionOnly();
    }
    _boundRestaurantId = restaurantId;
    _loadingConfig = true;
    _error = null;
    notifyListeners();
    try {
      _config = await ApiService.instance.fetchSpinWheelPublicConfig(
        restaurantId: restaurantId,
      );
      if (!(_config?.isEnabled ?? false)) {
        _flowComplete = true;
      }
    } catch (e) {
      _config = const SpinWheelPublicConfig(isEnabled: false);
      _flowComplete = true;
      _error = e.toString();
    }
    _loadingConfig = false;
    notifyListeners();
  }

  Future<SpinWheelClaim?> executeSpin() async {
    final rid = _boundRestaurantId;
    if (rid == null || rid.isEmpty) return null;
    if (_spinning) return null;
    _spinning = true;
    _error = null;
    notifyListeners();
    try {
      final map = await ApiService.instance.spinWheelSpin(
        restaurantId: rid,
        sessionToken: _sessionToken,
      );
      _sessionToken = map['sessionToken']?.toString();
      final claim = SpinWheelClaim.fromSpinResponse(map);
      _pendingClaim = claim;
      _spinning = false;
      notifyListeners();
      return claim;
    } catch (e) {
      _spinning = false;
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  Future<bool> bindPhoneToClaim(String phone) async {
    final claim = _pendingClaim;
    if (claim == null || claim.id.isEmpty) return false;
    _error = null;
    notifyListeners();
    try {
      await ApiService.instance.spinWheelClaimPhone(
        claimId: claim.id,
        phone: phone,
      );
      _activeClaim = claim;
      _pendingClaim = null;
      _flowComplete = true;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  void markSkipped() {
    _flowComplete = true;
    _pendingClaim = null;
    notifyListeners();
  }

  void restoreActiveClaim(SpinWheelClaim claim) {
    _activeClaim = claim;
    _flowComplete = true;
    notifyListeners();
  }

  void _resetSessionOnly() {
    _flowComplete = false;
    _pendingClaim = null;
    _activeClaim = null;
    _sessionToken = null;
    _config = null;
  }

  void clearRestaurant() {
    _boundRestaurantId = null;
    _resetSessionOnly();
    notifyListeners();
  }
}