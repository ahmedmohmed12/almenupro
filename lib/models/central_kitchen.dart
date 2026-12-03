class CentralKitchenProduct {
  const CentralKitchenProduct({
    required this.id,
    required this.name,
    required this.unitPrice,
  });

  final String id;
  final String name;
  final double unitPrice;

  factory CentralKitchenProduct.fromJson(Map<String, dynamic> json) {
    return CentralKitchenProduct(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ??
          (json['unit_price'] as num?)?.toDouble() ??
          0,
    );
  }
}

class CentralKitchenBranch {
  const CentralKitchenBranch({
    required this.id,
    required this.name,
    required this.openBalance,
  });

  final String id;
  final String name;
  final double openBalance;

  factory CentralKitchenBranch.fromJson(Map<String, dynamic> json) {
    return CentralKitchenBranch(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      openBalance: (json['openBalance'] as num?)?.toDouble() ??
          (json['open_balance'] as num?)?.toDouble() ??
          0,
    );
  }
}

class CentralKitchenDispatchLine {
  const CentralKitchenDispatchLine({
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final String productId;
  final String productName;
  final int quantity;
  final double unitPrice;
  final double lineTotal;

  factory CentralKitchenDispatchLine.fromJson(Map<String, dynamic> json) {
    return CentralKitchenDispatchLine(
      productId: json['productId']?.toString() ?? json['product_id']?.toString() ?? '',
      productName: json['productName']?.toString() ?? json['product_name']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toInt() ?? 0,
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
      lineTotal: (json['lineTotal'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenDispatch {
  const CentralKitchenDispatch({
    required this.id,
    required this.invoiceNo,
    required this.branchId,
    required this.branchName,
    required this.lines,
    required this.total,
    required this.createdAt,
    this.note = '',
  });

  final String id;
  final String invoiceNo;
  final String branchId;
  final String branchName;
  final List<CentralKitchenDispatchLine> lines;
  final double total;
  final String createdAt;
  final String note;

  factory CentralKitchenDispatch.fromJson(Map<String, dynamic> json) {
    final rawLines = json['lines'] as List<dynamic>? ?? [];
    return CentralKitchenDispatch(
      id: json['id']?.toString() ?? '',
      invoiceNo: json['invoiceNo']?.toString() ?? '',
      branchId: json['branchId']?.toString() ?? '',
      branchName: json['branchName']?.toString() ?? '',
      lines: rawLines
          .whereType<Map>()
          .map((row) => CentralKitchenDispatchLine.fromJson(Map<String, dynamic>.from(row)))
          .toList(),
      total: (json['total'] as num?)?.toDouble() ?? 0,
      createdAt: json['createdAt']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
    );
  }
}

class CentralKitchenSettlement {
  const CentralKitchenSettlement({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.amount,
    required this.closedAt,
    this.note = '',
    this.scope = '',
    this.kind = '',
    this.paidAmount = 0,
    this.previousBalance = 0,
    this.remainingBalance = 0,
  });

  final String id;
  final String branchId;
  final String branchName;
  final double amount;
  final String closedAt;
  final String note;
  final String scope;
  final String kind;
  final double paidAmount;
  final double previousBalance;
  final double remainingBalance;

  bool get isPartial => kind == 'partial';

  factory CentralKitchenSettlement.fromJson(Map<String, dynamic> json) {
    final paid =
        (json['paidAmount'] as num?)?.toDouble() ??
        (json['amount'] as num?)?.toDouble() ??
        0;
    return CentralKitchenSettlement(
      id: json['id']?.toString() ?? '',
      branchId: json['branchId']?.toString() ?? '',
      branchName: json['branchName']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? paid,
      closedAt: json['closedAt']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      scope: json['scope']?.toString() ?? '',
      kind: json['kind']?.toString() ?? '',
      paidAmount: paid,
      previousBalance: (json['previousBalance'] as num?)?.toDouble() ?? 0,
      remainingBalance: (json['remainingBalance'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenState {
  const CentralKitchenState({
    required this.products,
    required this.branches,
    required this.dispatches,
    required this.settlements,
    required this.openTotal,
  });

  final List<CentralKitchenProduct> products;
  final List<CentralKitchenBranch> branches;
  final List<CentralKitchenDispatch> dispatches;
  final List<CentralKitchenSettlement> settlements;
  final double openTotal;

  factory CentralKitchenState.fromJson(Map<String, dynamic> json) {
    List<T> mapList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
      final raw = json[key] as List<dynamic>? ?? [];
      return raw
          .whereType<Map>()
          .map((row) => fromJson(Map<String, dynamic>.from(row)))
          .toList();
    }

    return CentralKitchenState(
      products: mapList('products', CentralKitchenProduct.fromJson),
      branches: mapList('branches', CentralKitchenBranch.fromJson),
      dispatches: mapList('dispatches', CentralKitchenDispatch.fromJson),
      settlements: mapList('settlements', CentralKitchenSettlement.fromJson),
      openTotal: (json['openTotal'] as num?)?.toDouble() ?? 0,
    );
  }
}