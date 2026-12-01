import 'package:almenupro/services/admin_auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('purchaser permission key is stable', () {
    expect(AdminAuthService.purchaserPermissionKey, 'manage_purchases');
  });
}