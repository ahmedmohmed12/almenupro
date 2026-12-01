import 'package:almenupro/widgets/admin/inventory/inventory_module_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('InventoryModulePage builds header tabs', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: InventoryModulePage(),
      ),
    );
    await tester.pump();

    expect(find.text('المخزون والتكلفة'), findsOneWidget);
    expect(find.text('المواد والتحضيرات'), findsOneWidget);
    expect(find.text('الحركات اليومية'), findsOneWidget);
    expect(find.text('التقارير'), findsOneWidget);
    expect(find.text('مستويات المخزون'), findsOneWidget);
  });
}