import 'pos_network_print_target.dart';

Future<bool> bridgeHealthOk({String bridgeUrl = 'http://127.0.0.1:9105'}) async =>
    false;

Future<bool> printToNetworkPrinter({
  required PosNetworkPrintTarget target,
  required String ip,
  required int port,
  required String payload,
  String bridgeUrl = 'http://127.0.0.1:9105',
  bool arabic = true,
  int copies = 1,
}) async =>
    false;