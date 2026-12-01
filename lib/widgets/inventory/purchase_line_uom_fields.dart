import 'package:flutter/material.dart';

import '../../utils/inventory_uom.dart';

/// Purchase qty/cost with unit picker + live base-stock preview.
class PurchaseLineUomFields extends StatefulWidget {
  const PurchaseLineUomFields({
    super.key,
    required this.item,
    required this.qtyController,
    required this.costController,
    this.purchaseUnitId,
    this.onPurchaseUnitChanged,
  });

  final Map<String, dynamic>? item;
  final TextEditingController qtyController;
  final TextEditingController costController;
  final String? purchaseUnitId;
  final ValueChanged<String?>? onPurchaseUnitChanged;

  @override
  State<PurchaseLineUomFields> createState() => _PurchaseLineUomFieldsState();
}

class _PurchaseLineUomFieldsState extends State<PurchaseLineUomFields> {
  String? _unitId;

  @override
  void initState() {
    super.initState();
    _unitId = widget.purchaseUnitId;
    widget.qtyController.addListener(_onFields);
    widget.costController.addListener(_onFields);
  }

  @override
  void didUpdateWidget(covariant PurchaseLineUomFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item?['id'] != widget.item?['id']) {
      final units = InventoryUom.purchasingUnits(widget.item);
      _unitId = units.isNotEmpty ? units.first['id']?.toString() : null;
      widget.onPurchaseUnitChanged?.call(_unitId);
    }
  }

  @override
  void dispose() {
    widget.qtyController.removeListener(_onFields);
    widget.costController.removeListener(_onFields);
    super.dispose();
  }

  void _onFields() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final units = InventoryUom.purchasingUnits(item);
    if (_unitId == null && units.isNotEmpty) {
      _unitId = units.first['id']?.toString();
    }
    final q = double.tryParse(widget.qtyController.text) ?? 0;
    final c = double.tryParse(widget.costController.text) ?? 0;
    String preview = 'اختر مادة ووحدة شراء';
    if (item != null && q > 0) {
      preview = InventoryUom.preview(
        item: item,
        qtyInPurchaseUom: q,
        unitCostInPurchaseUom: c,
        purchaseUnitId: _unitId,
      )['previewMessageAr'] as String;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (units.length > 1)
          DropdownButtonFormField<String>(
            value: units.any((u) => u['id']?.toString() == _unitId) ? _unitId : units.first['id']?.toString(),
            decoration: const InputDecoration(
              labelText: 'وحدة الشراء',
              border: OutlineInputBorder(),
            ),
            items: units
                .map(
                  (u) => DropdownMenuItem(
                    value: u['id']?.toString(),
                    child: Text(
                      '${u['name']} (= ${u['factorToStorage']} ${InventoryUom.labelAr(item?['storageUom']?.toString() ?? item?['recipeUom']?.toString() ?? '')})',
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              setState(() => _unitId = v);
              widget.onPurchaseUnitChanged?.call(v);
            },
          ),
        if (units.length > 1) const SizedBox(height: 8),
        TextField(
          controller: widget.qtyController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: units.length == 1 ? 'كمية (${units.first['name']})' : 'الكمية',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: widget.costController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'سعر الوحدة (د.ك)',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6F9),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            preview,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF37474F)),
          ),
        ),
      ],
    );
  }
}