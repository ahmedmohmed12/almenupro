import 'package:almenupro/services/inventory_api_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('InventoryItemMutationException carries errorCode and warnings', () {
    final ex = InventoryItemMutationException(
      'يتطلب التعديل تأكيداً',
      errorCode: 'SENSITIVE_CHANGE_WARNING',
      warnings: [
        {'messageAr': 'تغيير معامل التخزين'},
      ],
    );
    expect(ex.errorCode, 'SENSITIVE_CHANGE_WARNING');
    expect(ex.warnings, isNotEmpty);
    expect(ex.toString(), contains('تأكيداً'));
  });
}