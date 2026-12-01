import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'pos_network_print_target.dart';

Future<bool> bridgeHealthOk({String bridgeUrl = 'http://127.0.0.1:9105'}) async {
  final base = bridgeUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty) return false;
  try {
    final response = await http
        .get(Uri.parse('$base/health'))
        .timeout(const Duration(seconds: 2));
    if (response.statusCode != 200) return false;
    final decoded = jsonDecode(response.body);
    return decoded is Map && decoded['ok'] == true;
  } catch (error) {
    if (kDebugMode) {
      debugPrint('Print bridge health failed: $error');
    }
    return false;
  }
}

Future<bool> printToNetworkPrinter({
  required PosNetworkPrintTarget target,
  required String ip,
  required int port,
  required String payload,
  String bridgeUrl = 'http://127.0.0.1:9105',
  bool arabic = true,
  int copies = 1,
}) async {
  final cleanIp = ip.trim();
  if (cleanIp.isEmpty) {
    throw Exception('Printer IP is required');
  }
  if (payload.trim().isEmpty) {
    throw Exception('Empty print payload');
  }
  final base = bridgeUrl.trim().replaceAll(RegExp(r'/+$'), '');
  if (base.isEmpty) {
    throw Exception('Print bridge URL is missing');
  }

  final uri = Uri.parse('$base/print');
  final safeCopies = copies.clamp(1, 5);
  final body = jsonEncode({
    'target': target.name,
    'ip': cleanIp,
    'port': port.clamp(1, 65535),
    'text': payload,
    'arabic': arabic,
    'cut': true,
    'copies': safeCopies,
  });

  try {
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(const Duration(seconds: 12));

    if (response.statusCode != 200) {
      var message = 'Print bridge error (${response.statusCode})';
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          final err = decoded['error']?.toString().trim();
          if (err != null && err.isNotEmpty) message = err;
        }
      } catch (_) {}
      throw Exception(message);
    }

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['ok'] == true) return true;
    } catch (_) {}
    return true;
  } catch (error) {
    if (error is Exception) rethrow;
    throw Exception(error.toString());
  }
}