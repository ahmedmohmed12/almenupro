class CentralKitchenRecipeLine {
  const CentralKitchenRecipeLine({
    required this.rawMaterialId,
    required this.qtyPerUnit,
  });

  final String rawMaterialId;
  final double qtyPerUnit;

  Map<String, dynamic> toJson() => {
        'rawMaterialId': rawMaterialId,
        'qtyPerUnit': qtyPerUnit,
      };

  factory CentralKitchenRecipeLine.fromJson(Map<String, dynamic> json) {
    return CentralKitchenRecipeLine(
      rawMaterialId: json['rawMaterialId']?.toString() ?? '',
      qtyPerUnit: (json['qtyPerUnit'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenProduct {
  const CentralKitchenProduct({
    required this.id,
    required this.name,
    required this.unitPrice,
    this.unitCost = 0,
    this.recipe = const [],
  });

  final String id;
  final String name;
  final double unitPrice;
  final double unitCost;
  final List<CentralKitchenRecipeLine> recipe;

  double get marginPct =>
      unitPrice > 0 ? ((unitPrice - unitCost) / unitPrice) * 100 : 0;

  factory CentralKitchenProduct.fromJson(Map<String, dynamic> json) {
    final rawRecipe = json['recipe'] as List<dynamic>? ?? [];
    return CentralKitchenProduct(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      unitPrice: (json['unitPrice'] as num?)?.toDouble() ??
          (json['unit_price'] as num?)?.toDouble() ??
          0,
      unitCost: (json['unitCost'] as num?)?.toDouble() ?? 0,
      recipe: rawRecipe
          .whereType<Map>()
          .map((r) => CentralKitchenRecipeLine.fromJson(Map<String, dynamic>.from(r)))
          .toList(),
    );
  }
}

class CentralKitchenRawMaterial {
  const CentralKitchenRawMaterial({
    required this.id,
    required this.name,
    required this.unit,
    required this.currentQty,
    required this.unitCost,
    required this.minStock,
  });

  final String id;
  final String name;
  final String unit;
  final double currentQty;
  final double unitCost;
  final double minStock;

  factory CentralKitchenRawMaterial.fromJson(Map<String, dynamic> json) {
    return CentralKitchenRawMaterial(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      unit: json['unit']?.toString() ?? 'وحدة',
      currentQty: (json['currentQty'] as num?)?.toDouble() ?? 0,
      unitCost: (json['unitCost'] as num?)?.toDouble() ?? 0,
      minStock: (json['minStock'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenPurchase {
  const CentralKitchenPurchase({
    required this.id,
    required this.supplierName,
    required this.totalWithTax,
    required this.purchaseDate,
    this.amountDue = 0,
    this.lineCount = 0,
  });

  final String id;
  final String supplierName;
  final double totalWithTax;
  final String purchaseDate;
  final double amountDue;
  final int lineCount;

  factory CentralKitchenPurchase.fromJson(Map<String, dynamic> json) {
    final lines = json['lines'] as List<dynamic>? ?? [];
    return CentralKitchenPurchase(
      id: json['id']?.toString() ?? '',
      supplierName:
          json['supplierName']?.toString() ?? json['vendorName']?.toString() ?? 'مورد',
      totalWithTax: (json['totalWithTax'] as num?)?.toDouble() ??
          (json['subtotal'] as num?)?.toDouble() ??
          0,
      purchaseDate: json['purchaseDate']?.toString() ?? json['createdAt']?.toString() ?? '',
      amountDue: (json['amountDue'] as num?)?.toDouble() ?? 0,
      lineCount: lines.length,
    );
  }
}

class CentralKitchenSupplier {
  const CentralKitchenSupplier({
    required this.id,
    required this.name,
    this.phone = '',
    this.notes = '',
    this.purchases = 0,
    this.paid = 0,
    this.remaining = 0,
  });

  final String id;
  final String name;
  final String phone;
  final String notes;
  final double purchases;
  final double paid;
  final double remaining;

  factory CentralKitchenSupplier.fromJson(Map<String, dynamic> json) {
    return CentralKitchenSupplier(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
      purchases: (json['purchases'] as num?)?.toDouble() ?? 0,
      paid: (json['paid'] as num?)?.toDouble() ?? 0,
      remaining: (json['remaining'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenOperatingExpense {
  const CentralKitchenOperatingExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.date,
    this.category = '',
    this.notes = '',
  });

  final String id;
  final String title;
  final double amount;
  final String date;
  final String category;
  final String notes;

  factory CentralKitchenOperatingExpense.fromJson(Map<String, dynamic> json) {
    return CentralKitchenOperatingExpense(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      date: json['date']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
    );
  }
}

class CentralKitchenPnL {
  const CentralKitchenPnL({
    required this.revenue,
    required this.cogs,
    required this.expenses,
    required this.supplierDue,
    required this.net,
    required this.marginPct,
  });

  final double revenue;
  final double cogs;
  final double expenses;
  final double supplierDue;
  final double net;
  final double marginPct;

  factory CentralKitchenPnL.fromJson(Map<String, dynamic> json) {
    return CentralKitchenPnL(
      revenue: (json['revenue'] as num?)?.toDouble() ?? 0,
      cogs: (json['cogs'] as num?)?.toDouble() ?? 0,
      expenses: (json['expenses'] as num?)?.toDouble() ?? 0,
      supplierDue: (json['supplierDue'] as num?)?.toDouble() ?? 0,
      net: (json['net'] as num?)?.toDouble() ?? 0,
      marginPct: (json['marginPct'] as num?)?.toDouble() ?? 0,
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
    this.cogsTotal = 0,
  });

  final String id;
  final String invoiceNo;
  final String branchId;
  final String branchName;
  final List<CentralKitchenDispatchLine> lines;
  final double total;
  final String createdAt;
  final String note;
  final double cogsTotal;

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
      cogsTotal: (json['cogsTotal'] as num?)?.toDouble() ?? 0,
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
    this.rawMaterials = const [],
    this.suppliers = const [],
    this.purchases = const [],
    this.operatingExpenses = const [],
    this.stockAlertCount = 0,
  });

  final List<CentralKitchenProduct> products;
  final List<CentralKitchenBranch> branches;
  final List<CentralKitchenDispatch> dispatches;
  final List<CentralKitchenSettlement> settlements;
  final double openTotal;
  final List<CentralKitchenRawMaterial> rawMaterials;
  final List<CentralKitchenSupplier> suppliers;
  final List<CentralKitchenPurchase> purchases;
  final List<CentralKitchenOperatingExpense> operatingExpenses;
  final int stockAlertCount;

  factory CentralKitchenState.fromJson(Map<String, dynamic> json) {
    List<T> mapList<T>(String key, T Function(Map<String, dynamic>) fromJson) {
      final raw = json[key] as List<dynamic>? ?? [];
      return raw
          .whereType<Map>()
          .map((row) => fromJson(Map<String, dynamic>.from(row)))
          .toList();
    }

    final alerts = json['stockAlerts'];
    final alertCount = alerts is Map ? (alerts['count'] as num?)?.toInt() ?? 0 : 0;

    return CentralKitchenState(
      products: mapList('products', CentralKitchenProduct.fromJson),
      branches: mapList('branches', CentralKitchenBranch.fromJson),
      dispatches: mapList('dispatches', CentralKitchenDispatch.fromJson),
      settlements: mapList('settlements', CentralKitchenSettlement.fromJson),
      openTotal: (json['openTotal'] as num?)?.toDouble() ?? 0,
      rawMaterials: mapList('rawMaterials', CentralKitchenRawMaterial.fromJson),
      suppliers: mapList('suppliers', CentralKitchenSupplier.fromJson),
      purchases: mapList('purchases', CentralKitchenPurchase.fromJson),
      operatingExpenses: mapList('operatingExpenses', CentralKitchenOperatingExpense.fromJson),
      stockAlertCount: alertCount,
    );
  }
}