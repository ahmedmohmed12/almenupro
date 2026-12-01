class WamdPayment {
  const WamdPayment({
    required this.id,
    required this.orderId,
    required this.amount,
    required this.status,
    this.invoiceNumber,
    this.shiftId = '',
    this.cashierId = '',
    this.cashierName = '',
    this.rejectionReason,
    this.createdAt,
    this.reviewedAt,
    this.employeeId,
    this.liabilityRecorded = false,
  });

  final String id;
  final String orderId;
  final String? invoiceNumber;
  final String shiftId;
  final String cashierId;
  final String cashierName;
  final double amount;
  final String status;
  final String? rejectionReason;
  final String? createdAt;
  final String? reviewedAt;
  final String? employeeId;
  final bool liabilityRecorded;

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  factory WamdPayment.fromJson(Map<String, dynamic> json) {
    return WamdPayment(
      id: json['id']?.toString() ?? '',
      orderId: (json['orderId'] ?? json['order_id'])?.toString() ?? '',
      invoiceNumber:
          (json['invoiceNumber'] ?? json['invoice_number'])?.toString(),
      shiftId: (json['shiftId'] ?? json['shift_id'])?.toString() ?? '',
      cashierId: (json['cashierId'] ?? json['cashier_id'])?.toString() ?? '',
      cashierName:
          (json['cashierName'] ?? json['cashier_name'])?.toString() ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      status: (json['status'] ?? 'pending').toString(),
      rejectionReason:
          (json['rejectionReason'] ?? json['rejection_reason'])?.toString(),
      createdAt: (json['createdAt'] ?? json['created_at'])?.toString(),
      reviewedAt: (json['reviewedAt'] ?? json['reviewed_at'])?.toString(),
      employeeId: (json['employeeId'] ?? json['employee_id'])?.toString(),
      liabilityRecorded:
          json['liabilityRecorded'] == true || json['liability_recorded'] == true,
    );
  }
}