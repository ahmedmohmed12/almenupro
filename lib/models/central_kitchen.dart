class CentralKitchenRecipeLine {
  const CentralKitchenRecipeLine({
    this.rawMaterialId = '',
    this.doughBatchId,
    this.doughBatchName,
    this.prepItemId,
    this.prepItemName,
    this.consumptionUom,
    required this.qtyPerUnit,
  });

  final String rawMaterialId;
  final String? doughBatchId;
  final String? doughBatchName;
  final String? prepItemId;
  final String? prepItemName;
  final String? consumptionUom;
  final double qtyPerUnit;

  bool get isDough => doughBatchId != null && doughBatchId!.isNotEmpty;

  bool get isPrep => prepItemId != null && prepItemId!.isNotEmpty;

  Map<String, dynamic> toJson() => {
        if (rawMaterialId.isNotEmpty) 'rawMaterialId': rawMaterialId,
        if (doughBatchId != null && doughBatchId!.isNotEmpty) 'doughBatchId': doughBatchId,
        if (doughBatchName != null && doughBatchName!.isNotEmpty) 'doughBatchName': doughBatchName,
        if (prepItemId != null && prepItemId!.isNotEmpty) 'prepItemId': prepItemId,
        if (prepItemName != null && prepItemName!.isNotEmpty) 'prepItemName': prepItemName,
        if (consumptionUom != null && consumptionUom!.isNotEmpty) 'consumptionUom': consumptionUom,
        'qtyPerUnit': qtyPerUnit,
      };

  factory CentralKitchenRecipeLine.fromJson(Map<String, dynamic> json) {
    return CentralKitchenRecipeLine(
      rawMaterialId: json['rawMaterialId']?.toString() ?? '',
      doughBatchId: json['doughBatchId']?.toString(),
      doughBatchName: json['doughBatchName']?.toString() ?? json['componentLabel']?.toString(),
      prepItemId: json['prepItemId']?.toString(),
      prepItemName: json['prepItemName']?.toString() ?? json['componentLabel']?.toString(),
      consumptionUom: json['consumptionUom']?.toString() ?? json['uom']?.toString(),
      qtyPerUnit: (json['qtyPerUnit'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenPrepLine {
  const CentralKitchenPrepLine({
    required this.rawMaterialId,
    required this.name,
    required this.qty,
    required this.lineCost,
  });

  final String rawMaterialId;
  final String name;
  final double qty;
  final double lineCost;

  factory CentralKitchenPrepLine.fromJson(Map<String, dynamic> json) {
    return CentralKitchenPrepLine(
      rawMaterialId: json['rawMaterialId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      qty: (json['qty'] as num?)?.toDouble() ?? 0,
      lineCost: (json['lineCost'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenPrepLastProduction {
  const CentralKitchenPrepLastProduction({
    required this.totalYieldQty,
    required this.batches,
    required this.batchCost,
    this.lines = const [],
  });

  final double totalYieldQty;
  final double batches;
  final double batchCost;
  final List<CentralKitchenPrepLine> lines;

  factory CentralKitchenPrepLastProduction.fromJson(Map<String, dynamic> json) {
    return CentralKitchenPrepLastProduction(
      totalYieldQty: (json['totalYieldQty'] as num?)?.toDouble() ?? 0,
      batches: (json['batches'] as num?)?.toDouble() ?? 1,
      batchCost: (json['batchCost'] as num?)?.toDouble() ?? 0,
      lines: (json['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => CentralKitchenPrepLine.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class CentralKitchenRawShortageRow {
  const CentralKitchenRawShortageRow({
    required this.rawMaterialId,
    required this.name,
    required this.currentQty,
    required this.minStock,
    required this.suggestedPurchaseQty,
    this.storageUom = 'kg',
    this.demandFromPrepRecipe = 0,
    this.demandFromProductRecipes = 0,
  });

  final String rawMaterialId;
  final String name;
  final double currentQty;
  final double minStock;
  final double suggestedPurchaseQty;
  final String storageUom;
  final double demandFromPrepRecipe;
  final double demandFromProductRecipes;

  factory CentralKitchenRawShortageRow.fromJson(Map<String, dynamic> json) {
    return CentralKitchenRawShortageRow(
      rawMaterialId: json['rawMaterialId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      currentQty: (json['currentQty'] as num?)?.toDouble() ?? 0,
      minStock: (json['minStock'] as num?)?.toDouble() ?? 0,
      suggestedPurchaseQty: (json['suggestedPurchaseQty'] as num?)?.toDouble() ?? 0,
      storageUom: json['storageUom']?.toString() ?? 'kg',
      demandFromPrepRecipe: (json['demandFromPrepRecipe'] as num?)?.toDouble() ?? 0,
      demandFromProductRecipes: (json['demandFromProductRecipes'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenPrepItem {
  const CentralKitchenPrepItem({
    required this.id,
    required this.name,
    required this.totalCost,
    required this.totalYieldQty,
    required this.costPerRecipeUom,
    this.yieldUom = 'g',
    this.recipeUom = 'g',
    this.doughBatchId,
    this.currentQty = 0,
    this.lines = const [],
    this.lastProduction,
  });

  final String id;
  final String name;
  final double totalCost;
  final double totalYieldQty;
  final double costPerRecipeUom;
  final String yieldUom;
  final String recipeUom;
  final String? doughBatchId;
  final double currentQty;
  final List<CentralKitchenPrepLine> lines;
  final CentralKitchenPrepLastProduction? lastProduction;

  /// مكونات آخر تحضير، وإلا التركيبة المرجعية المحفوظة.
  List<CentralKitchenPrepLine> get reproduceLines {
    if (lastProduction != null && lastProduction!.lines.isNotEmpty) {
      return lastProduction!.lines;
    }
    return lines;
  }

  double get reproduceYieldQty =>
      lastProduction != null && lastProduction!.totalYieldQty > 0
          ? lastProduction!.totalYieldQty
          : totalYieldQty;

  static double qtyInRecipeUom({
    required CentralKitchenPrepItem prep,
    required double qty,
    required String consumptionUom,
  }) {
    final base = prep.recipeUom.toLowerCase();
    final uom = consumptionUom.toLowerCase();
    if (uom == base) return qty;
    if (base == 'g' && uom == 'kg') return qty * 1000;
    if (base == 'kg' && uom == 'g') return qty / 1000;
    if (base == 'ml' && uom == 'l') return qty * 1000;
    if (base == 'l' && uom == 'ml') return qty / 1000;
    if (uom == 'unit' || uom == 'piece' || uom == 'pcs') {
      return prep.totalYieldQty > 0 ? qty * prep.totalYieldQty : qty;
    }
    return qty;
  }

  double lineCost(double qty, String consumptionUom) {
    final qBase = qtyInRecipeUom(prep: this, qty: qty, consumptionUom: consumptionUom);
    return double.parse((qBase * costPerRecipeUom).toStringAsFixed(3));
  }

  static List<String> consumptionUomChoices(String recipeUom) {
    final b = recipeUom.toLowerCase();
    if (b == 'g' || b == 'kg') return const ['g', 'kg', 'unit'];
    if (b == 'ml' || b == 'l') return const ['ml', 'l', 'unit'];
    return const ['unit', 'g', 'kg', 'l'];
  }

  factory CentralKitchenPrepItem.fromJson(Map<String, dynamic> json) {
    final totalYield = (json['totalYieldQty'] as num?)?.toDouble() ?? 0;
    final totalCost = (json['totalCost'] as num?)?.toDouble() ?? 0;
    final per = (json['costPerRecipeUom'] as num?)?.toDouble();
    final recipeUom = json['recipeUom']?.toString() ?? json['yieldUom']?.toString() ?? 'g';
    return CentralKitchenPrepItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      totalCost: totalCost,
      totalYieldQty: totalYield,
      costPerRecipeUom: per ?? (totalYield > 0.0005 ? totalCost / totalYield : 0),
      yieldUom: json['yieldUom']?.toString() ?? recipeUom,
      recipeUom: recipeUom,
      doughBatchId: json['doughBatchId']?.toString(),
      currentQty: (json['currentQty'] as num?)?.toDouble() ?? 0,
      lines: (json['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => CentralKitchenPrepLine.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      lastProduction: json['lastProduction'] is Map
          ? CentralKitchenPrepLastProduction.fromJson(
              Map<String, dynamic>.from(json['lastProduction'] as Map),
            )
          : null,
    );
  }
}

class CentralKitchenDoughBatch {
  const CentralKitchenDoughBatch({
    required this.id,
    required this.name,
    required this.totalCost,
    required this.totalYieldQty,
    required this.costPerYieldUnit,
    this.yieldUom = 'g',
    this.lines = const [],
    this.allocations = const [],
  });

  final String id;
  final String name;
  final double totalCost;
  final double totalYieldQty;
  final double costPerYieldUnit;
  final String yieldUom;
  final List<CentralKitchenDoughLine> lines;
  final List<CentralKitchenDoughAllocation> allocations;

  factory CentralKitchenDoughBatch.fromJson(Map<String, dynamic> json) {
    return CentralKitchenDoughBatch(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'عجنة',
      totalCost: (json['totalCost'] as num?)?.toDouble() ?? 0,
      totalYieldQty: (json['totalYieldQty'] as num?)?.toDouble() ?? 0,
      costPerYieldUnit: (json['costPerYieldUnit'] as num?)?.toDouble() ?? 0,
      yieldUom: json['yieldUom']?.toString() ?? 'g',
      lines: (json['lines'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => CentralKitchenDoughLine.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      allocations: (json['allocations'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => CentralKitchenDoughAllocation.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class CentralKitchenDoughLine {
  const CentralKitchenDoughLine({
    required this.rawMaterialId,
    required this.name,
    required this.qty,
    required this.lineCost,
  });

  final String rawMaterialId;
  final String name;
  final double qty;
  final double lineCost;

  factory CentralKitchenDoughLine.fromJson(Map<String, dynamic> json) {
    return CentralKitchenDoughLine(
      rawMaterialId: json['rawMaterialId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      qty: (json['qty'] as num?)?.toDouble() ?? 0,
      lineCost: (json['lineCost'] as num?)?.toDouble() ?? 0,
    );
  }
}

class CentralKitchenDoughAllocation {
  const CentralKitchenDoughAllocation({
    required this.productId,
    required this.qtyPerUnit,
    this.productName = '',
    this.doughCostPerUnit = 0,
  });

  final String productId;
  final String productName;
  final double qtyPerUnit;
  final double doughCostPerUnit;

  factory CentralKitchenDoughAllocation.fromJson(Map<String, dynamic> json) {
    return CentralKitchenDoughAllocation(
      productId: json['productId']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      qtyPerUnit: (json['qtyPerUnit'] as num?)?.toDouble() ?? 0,
      doughCostPerUnit: (json['doughCostPerUnit'] as num?)?.toDouble() ?? 0,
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
    this.category = 'خام',
    this.itemType = 'RAW',
    this.storageUom = 'kg',
    this.recipeUom = 'g',
    this.storageToRecipeFactor = 1000,
    this.purchasingUnits = const [],
    this.unitPresetId,
  });

  final String id;
  final String name;
  final String unit;
  final double currentQty;
  final double unitCost;
  final double minStock;
  final String category;
  final String itemType;
  final String storageUom;
  final String recipeUom;
  final double storageToRecipeFactor;
  final List<Map<String, dynamic>> purchasingUnits;
  final String? unitPresetId;

  double get unitCostPerRecipeUom =>
      storageToRecipeFactor > 0 ? unitCost / storageToRecipeFactor : unitCost;

  Map<String, dynamic> toInventoryItemMap() => {
        'id': id,
        'name': name,
        'itemType': itemType,
        'storageUom': storageUom,
        'recipeUom': recipeUom,
        'ingredientUom': recipeUom,
        'storageToRecipeFactor': storageToRecipeFactor,
        'conversionFactor': storageToRecipeFactor,
        'purchasingUnits': purchasingUnits,
        'currentQty': currentQty,
        'avgCost': unitCost,
        'minStockAlert': minStock,
      };

  factory CentralKitchenRawMaterial.fromJson(Map<String, dynamic> json) {
    final storage = json['storageUom']?.toString() ??
        json['unit']?.toString() ??
        'kg';
    final recipe = json['recipeUom']?.toString() ??
        json['ingredientUom']?.toString() ??
        storage;
    final factor = (json['storageToRecipeFactor'] as num?)?.toDouble() ??
        (json['conversionFactor'] as num?)?.toDouble() ??
        1;
    final rawPu = json['purchasingUnits'];
    final pu = rawPu is List
        ? rawPu
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];
    return CentralKitchenRawMaterial(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      unit: storage,
      currentQty: (json['currentQty'] as num?)?.toDouble() ?? 0,
      unitCost: (json['unitCost'] as num?)?.toDouble() ??
          (json['avgCost'] as num?)?.toDouble() ??
          0,
      minStock: (json['minStockAlert'] as num?)?.toDouble() ??
          (json['minStock'] as num?)?.toDouble() ??
          0,
      category: json['category']?.toString() ?? 'خام',
      itemType: json['itemType']?.toString() ?? 'RAW',
      storageUom: storage,
      recipeUom: recipe,
      storageToRecipeFactor: factor,
      purchasingUnits: pu,
      unitPresetId: json['unitPresetId']?.toString(),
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
    this.doughBatches = const [],
    this.prepItems = const [],
    this.operatingExpenses = const [],
    this.stockAlertCount = 0,
    this.rawShortageRows = const [],
  });

  final List<CentralKitchenProduct> products;
  final List<CentralKitchenBranch> branches;
  final List<CentralKitchenDispatch> dispatches;
  final List<CentralKitchenSettlement> settlements;
  final double openTotal;
  final List<CentralKitchenRawMaterial> rawMaterials;
  final List<CentralKitchenSupplier> suppliers;
  final List<CentralKitchenPurchase> purchases;
  final List<CentralKitchenDoughBatch> doughBatches;
  final List<CentralKitchenPrepItem> prepItems;
  final List<CentralKitchenOperatingExpense> operatingExpenses;
  final int stockAlertCount;
  final List<CentralKitchenRawShortageRow> rawShortageRows;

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
    final shortagePlan = json['rawShortagePlan'];
    final shortageItems = shortagePlan is Map ? shortagePlan['items'] : null;

    return CentralKitchenState(
      products: mapList('products', CentralKitchenProduct.fromJson),
      branches: mapList('branches', CentralKitchenBranch.fromJson),
      dispatches: mapList('dispatches', CentralKitchenDispatch.fromJson),
      settlements: mapList('settlements', CentralKitchenSettlement.fromJson),
      openTotal: (json['openTotal'] as num?)?.toDouble() ?? 0,
      rawMaterials: mapList('rawMaterials', CentralKitchenRawMaterial.fromJson),
      suppliers: mapList('suppliers', CentralKitchenSupplier.fromJson),
      purchases: mapList('purchases', CentralKitchenPurchase.fromJson),
      doughBatches: mapList('doughBatches', CentralKitchenDoughBatch.fromJson),
      prepItems: mapList('prepItems', CentralKitchenPrepItem.fromJson),
      operatingExpenses: mapList('operatingExpenses', CentralKitchenOperatingExpense.fromJson),
      stockAlertCount: alertCount,
      rawShortageRows: shortageItems is List
          ? shortageItems
              .whereType<Map>()
              .map((r) => CentralKitchenRawShortageRow.fromJson(Map<String, dynamic>.from(r)))
              .toList()
          : const [],
    );
  }
}