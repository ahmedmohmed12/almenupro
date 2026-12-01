import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum PosNetworkPrintTarget { kitchen, cashier }

/// Result of a network print attempt (local print bridge).
class PosNetworkPrintResult {
  const PosNetworkPrintResult({
    required this.ok,
    this.error,
    this.code,
    this.usedFallback = false,
  });

  final bool ok;
  final String? error;
  final String? code;
  final bool usedFallback;

  static const success = PosNetworkPrintResult(ok: true);
}

/// Unified entry: forwards to platform implementation (web → HTTP bridge).
Future<PosNetworkPrintResult> printToNetworkPrinter({
  required PosNetworkPrintTarget target,
  required String ip,
  required int port,
  required String payload,
  String bridgeUrl = 'http://127.0.0.1:9105',
  bool arabic = true,
  int copies = 1,
}) {
  return printToNetworkPrinterImpl(
    target: target,
    ip: ip,
    port: port,
    payload: payload,
    bridgeUrl: bridgeUrl,
    arabic: arabic,
    copies: copies,
  );
}

Future<bool> checkPrintBridgeHealth({String bridgeUrl = 'http://127.0.0.1:9105'}) {
  return checkPrintBridgeHealthImpl(bridgeUrl: bridgeUrl);
}

Future<PosNetworkPrintResult> printToNetworkPrinterImpl({
  required PosNetworkPrintTarget target,
  required String ip,
  required int port,
  required String payload,
  String bridgeUrl = 'http://127.0.0.1:9105',
  bool arabic = true,
  int copies = 1,
}) async {
  if (kIsWeb) {
    return _postToBridge(
      target: target,
      ip: ip,
      port: port,
      payload: payload,
      bridgeUrl: bridgeUrl,
      arabic: arabic,
      copies: copies,
    );
  }
  return const PosNetworkPrintResult(
    ok: false,
    error: 'Network printing is only supported on web POS',
    code: 'UNSUPPORTED_PLATFORM',
  );
}

Future<bool> checkPrintBridgeHealthImpl({String bridgeUrl = 'http://127.0.0.1:9105'}) async {
  if (!kIsWeb) return false;
  try {
    final uri = Uri.parse('${bridgeUrl.replaceAll(RegExp(r'/$'), '')}/health');
    final response = await http.get(uri).timeout(const Duration(seconds: 2));
    if (response.statusCode != 200) return false;
    final decoded = jsonDecode(response.body);
    return decoded is Map && decoded['ok'] == true;
  } catch (_) {
    return false;
  }
}

Future<PosNetworkPrintResult> _postToBridge({
  required PosNetworkPrintTarget target,
  required String ip,
  required int port,
  required String payload,
  required String bridgeUrl,
  required bool arabic,
  required int copies,
}) async {
  if (ip.trim().isEmpty) {
    return const PosNetworkPrintResult(
      ok: false,
      error: 'Printer IP is not configured',
      code: 'MISSING_IP',
    );
  }
  if (payload.trim().isEmpty) {
    return const PosNetworkPrintResult(
      ok: false,
      error: 'Empty print payload',
      code: 'EMPTY_PAYLOAD',
    );
  }

  final base = bridgeUrl.replaceAll(RegExp(r'/$'), '');
  final uri = Uri.parse('$base/print');
  final body = jsonEncode({
    'target': target.name,
    'ip': ip.trim(),
    'port': port.clamp(1, 65535),
    'text': payload,
    'arabic': arabic,
    'cut': true,
    'copies': copies.clamp(1, 5),
  });

  try {
    final response = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: body,
        )
        .timeout(const Duration(seconds: 12));

    Map<String, dynamic>? decoded;
    try {
      final raw = jsonDecode(response.body);
      if (raw is Map) decoded = Map<String, dynamic>.from(raw);
    } catch (_) {}

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded?['ok'] == false) {
        return PosNetworkPrintResult(
          ok: false,
          error: decoded?['error']?.toString() ?? 'Print bridge rejected job',
          code: decoded?['code']?.toString(),
        );
      }
      return PosNetworkPrintResult.success;
    }

    return PosNetworkPrintResult(
      ok: false,
      error: decoded?['error']?.toString() ??
          'Print bridge HTTP ${response.statusCode}',
      code: decoded?['code']?.toString() ?? 'BRIDGE_HTTP',
    );
  } catch (error) {
    final message = error.toString();
    final bridgeDown = message.contains('Connection refused') ||
        message.contains('Failed host lookup') ||
        message.contains('XMLHttpRequest') ||
        message.contains('ClientException');
    return PosNetworkPrintResult(
      ok: false,
      error: bridgeDown
          ? 'Local print bridge is not running (npm run print:bridge)'
          : message,
      code: bridgeDown ? 'BRIDGE_OFFLINE' : 'BRIDGE_ERROR',
    );
  }
}