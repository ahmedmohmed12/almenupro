import 'dart:async';

import 'package:flutter/material.dart';

import '../../../services/inventory_api_service.dart';
import '../../../services/super_admin_scope_service.dart';

class AdminInventoryShortageSummaryCard extends StatefulWidget {
  const AdminInventoryShortageSummaryCard({
    super.key,
    required this.onOpenPurchases,
    this.inventoryEnabled = true,
  });

  final VoidCallback onOpenPurchases;
  final bool inventoryEnabled;

  @override
  State<AdminInventoryShortageSummaryCard> createState() =>
      _AdminInventoryShortageSummaryCardState();
}

class _AdminInventoryShortageSummaryCardState
    extends State<AdminInventoryShortageSummaryCard> {
  Timer? _timer;
  var _loading = true;
  List<Map<String, dynamic>> _low = const [];
  List<Map<String, dynamic>> _out = const [];

  String get _restaurantId => SuperAdminScopeService.instance.effectiveRestaurantId;

  @override
  void initState() {
    super.initState();
    SuperAdminScopeService.instance.addListener(_onScope);
    _reload();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _reload());
  }

  @override
  void dispose() {
    _timer?.cancel();
    SuperAdminScopeService.instance.removeListener(_onScope);
    super.dispose();
  }

  void _onScope() => _reload();

  Future<void> _reload() async {
    if (!widget.inventoryEnabled || _restaurantId.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _low = const [];
        _out = const [];
      });
      return;
    }
    try {
      final enabled =
          await InventoryApiService.instance.fetchEnabled(restaurantId: _restaurantId);
      if (!enabled) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _low = const [];
          _out = const [];
        });
        return;
      }
      final data = await InventoryApiService.instance.fetchStockAlerts(
        restaurantId: _restaurantId,
      );
      if (!mounted) return;
      setState(() {
        _low = (data['lowStock'] as List?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList() ??
            const [];
        _out = (data['depleted'] as List?)
                ?.whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList() ??
            const [];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Widget _row(Map<String, dynamic> row) {
    final current = (row['currentQty'] as num?)?.toDouble() ?? 0;
    final min = (row['minLevel'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text(
        '${row['name']} — رصيد ${current.toStringAsFixed(2)} (الحد ${min.toStringAsFixed(2)})',
        style: const TextStyle(fontSize: 13),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.inventoryEnabled) return const SizedBox.shrink();
    if (_loading && _low.isEmpty && _out.isEmpty) {
      return const LinearProgressIndicator(minHeight: 2);
    }
    if (_low.isEmpty && _out.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ملخص نواقص المواد الخام',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            Text(
              'قربت تخلص (${_low.length}) · خلصت (${_out.length})',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (_out.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text('خلصت:', style: TextStyle(color: Color(0xFFC62828), fontWeight: FontWeight.w700)),
              ..._out.take(6).map(_row),
            ],
            if (_low.isNotEmpty) ...[
              const SizedBox(height: 6),
              const Text(
                'قربت تخلص:',
                style: TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w700),
              ),
              ..._low.take(6).map(_row),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: widget.onOpenPurchases,
                icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                label: const Text('فتح المشتريات والموردين'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}