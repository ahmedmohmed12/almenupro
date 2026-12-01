class CashierShiftExpense {
  const CashierShiftExpense({
    required this.id,
    required this.shiftId,
    required this.cashierId,
    required this.categoryId,
    required this.amount,
    required this.status,
    this.cashierName = '',
    this.note = '',
    this.receiptUrl,
    this.rejectionReason,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String shiftId;
  final String cashierId;
  final String cashierName;
  final String categoryId;
  final double amount;
  final String status;
  final String note;
  final String? receiptUrl;
  final String? rejectionReason;
  final String? createdAt;
  final String? updatedAt;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  factory CashierShiftExpense.fromJson(Map<String, dynamic> json) {
    return CashierShiftExpense(
      id: json['id']?.toString() ?? '',
      shiftId: (json['shiftId'] ?? json['shift_id'])?.toString() ?? '',
      cashierId: (json['cashierId'] ?? json['cashier_id'])?.toString() ?? '',
      cashierName: (json['cashierName'] ?? json['cashier_name'])?.toString() ?? '',
      categoryId: (json['categoryId'] ?? json['category_id'] ?? 'other').toString(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      status: (json['status'] ?? 'pending').toString(),
      note: (json['note'] ?? json['notes'] ?? '').toString(),
      receiptUrl: (json['receiptUrl'] ?? json['receipt_url'])?.toString(),
      rejectionReason:
          (json['rejectionReason'] ?? json['rejection_reason'])?.toString(),
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
      updatedAt: (json['updatedAt'] ?? json['updated_at'])?.toString(),
    );
  }

  Map<String, dynamic> toCreateJson() => {
        'categoryId': categoryId,
        'amount': amount,
        if (note.trim().isNotEmpty) 'note': note.trim(),
        if (receiptUrl != null && receiptUrl!.trim().isNotEmpty)
          'receiptUrl': receiptUrl!.trim(),
      };

  Map<String, dynamic> toPatchJson() => toCreateJson();
}

class CashierExpenseCategory {
  const CashierExpenseCategory({required this.id, required this.labelAr});

  final String id;
  final String labelAr;

  factory CashierExpenseCategory.fromJson(Map<String, dynamic> json) {
    return CashierExpenseCategory(
      id: json['id']?.toString() ?? 'other',
      labelAr: (json['labelAr'] ?? json['label_ar'] ?? json['id'])?.toString() ?? '',
    );
  }
}

String cashierExpenseStatusLabelAr(String status) {
  switch (status) {
    case 'approved':
      return 'معتمد';
    case 'rejected':
      return 'مرفوض';
    default:
      return 'قيد المراجعة';
  }
}

String cashierExpenseCategoryLabelAr(String id, [List<CashierExpenseCategory>? catalog]) {
  if (catalog != null) {
    for (final row in catalog) {
      if (row.id == id) return row.labelAr;
    }
  }
  switch (id) {
    case 'delivery_external':
      return 'توصيل خارجي / درايفر';
    case 'groceries':
      return 'مشتريات بقالة / تشغيل';
    case 'petty_cash':
      return 'نثريات';
    case 'maintenance_quick':
      return 'صيانة عاجلة';
    default:
      return 'أخرى';
  }
}