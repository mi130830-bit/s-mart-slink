class StockAuditSummary {
  final int totalItems;
  final double totalSystemCost;
  final int checkedCount;
  final int pendingCount;
  final int ghostZeroCount;
  final int countedCount;
  final int damagedCount;
  final int approvedCount;
  final double ghostCostWrittenOff;
  final double actualCostRetained;
  final double progressPercent;

  const StockAuditSummary({
    required this.totalItems,
    required this.totalSystemCost,
    required this.checkedCount,
    required this.pendingCount,
    required this.ghostZeroCount,
    required this.countedCount,
    required this.damagedCount,
    required this.approvedCount,
    required this.ghostCostWrittenOff,
    required this.actualCostRetained,
    required this.progressPercent,
  });

  factory StockAuditSummary.fromJson(Map<String, dynamic> json) {
    return StockAuditSummary(
      totalItems: int.tryParse(json['totalItems']?.toString() ?? '0') ?? 0,
      totalSystemCost:
          double.tryParse(json['totalSystemCost']?.toString() ?? '0') ?? 0.0,
      checkedCount:
          int.tryParse(json['checkedCount']?.toString() ?? '0') ?? 0,
      pendingCount:
          int.tryParse(json['pendingCount']?.toString() ?? '0') ?? 0,
      ghostZeroCount:
          int.tryParse(json['ghostZeroCount']?.toString() ?? '0') ?? 0,
      countedCount:
          int.tryParse(json['countedCount']?.toString() ?? '0') ?? 0,
      damagedCount:
          int.tryParse(json['damagedCount']?.toString() ?? '0') ?? 0,
      approvedCount:
          int.tryParse(json['approvedCount']?.toString() ?? '0') ?? 0,
      ghostCostWrittenOff:
          double.tryParse(json['ghostCostWrittenOff']?.toString() ?? '0') ??
          0.0,
      actualCostRetained:
          double.tryParse(json['actualCostRetained']?.toString() ?? '0') ??
          0.0,
      progressPercent:
          double.tryParse(json['progressPercent']?.toString() ?? '0') ?? 0.0,
    );
  }

  factory StockAuditSummary.empty() {
    return const StockAuditSummary(
      totalItems: 0,
      totalSystemCost: 0.0,
      checkedCount: 0,
      pendingCount: 0,
      ghostZeroCount: 0,
      countedCount: 0,
      damagedCount: 0,
      approvedCount: 0,
      ghostCostWrittenOff: 0.0,
      actualCostRetained: 0.0,
      progressPercent: 0.0,
    );
  }
}

class StockAuditCategory {
  final String categoryName;
  final int totalItems;
  final int checkedItems;
  final int pendingItems;
  final int approvedItems;
  final double totalCost;
  final double progressPercent;

  const StockAuditCategory({
    required this.categoryName,
    required this.totalItems,
    required this.checkedItems,
    required this.pendingItems,
    required this.approvedItems,
    required this.totalCost,
    required this.progressPercent,
  });

  factory StockAuditCategory.fromJson(Map<String, dynamic> json) {
    return StockAuditCategory(
      categoryName: json['categoryName']?.toString() ?? 'ไม่ระบุหมวด',
      totalItems: int.tryParse(json['totalItems']?.toString() ?? '0') ?? 0,
      checkedItems:
          int.tryParse(json['checkedItems']?.toString() ?? '0') ?? 0,
      pendingItems:
          int.tryParse(json['pendingItems']?.toString() ?? '0') ?? 0,
      approvedItems:
          int.tryParse(json['approvedItems']?.toString() ?? '0') ?? 0,
      totalCost: double.tryParse(json['totalCost']?.toString() ?? '0') ?? 0.0,
      progressPercent:
          double.tryParse(json['progressPercent']?.toString() ?? '0') ?? 0.0,
    );
  }
}

class StockAuditItem {
  final int id;
  final int productId;
  final String barcode;
  final String productName;
  final String categoryName;
  final String unitName;
  final double systemStock;
  final double costPrice;
  final double retailPrice;
  final String movementStatus;
  double? actualStock;
  String auditStatus; // PENDING, GHOST_ZERO, COUNTED, DAMAGED
  String? countedBy;
  String? countedAt;
  String? photoUrl;
  String? notes;
  bool isApproved;
  String? approvedBy;
  String? approvedAt;

  StockAuditItem({
    required this.id,
    required this.productId,
    required this.barcode,
    required this.productName,
    required this.categoryName,
    required this.unitName,
    required this.systemStock,
    required this.costPrice,
    required this.retailPrice,
    required this.movementStatus,
    this.actualStock,
    required this.auditStatus,
    this.countedBy,
    this.countedAt,
    this.photoUrl,
    this.notes,
    required this.isApproved,
    this.approvedBy,
    this.approvedAt,
  });

  factory StockAuditItem.fromJson(Map<String, dynamic> json) {
    return StockAuditItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      productId: int.tryParse(json['productId']?.toString() ?? '0') ?? 0,
      barcode: json['barcode']?.toString() ?? '',
      productName: json['productName']?.toString() ?? '',
      categoryName: json['categoryName']?.toString() ?? 'ไม่ระบุหมวด',
      unitName: json['unitName']?.toString() ?? 'ชิ้น',
      systemStock:
          double.tryParse(json['systemStock']?.toString() ?? '0') ?? 0.0,
      costPrice: double.tryParse(json['costPrice']?.toString() ?? '0') ?? 0.0,
      retailPrice:
          double.tryParse(json['retailPrice']?.toString() ?? '0') ?? 0.0,
      movementStatus: json['movementStatus']?.toString() ?? '',
      actualStock: json['actualStock'] != null
          ? double.tryParse(json['actualStock'].toString())
          : null,
      auditStatus: json['auditStatus']?.toString() ?? 'PENDING',
      countedBy: json['countedBy']?.toString(),
      countedAt: json['countedAt']?.toString(),
      photoUrl: json['photoUrl']?.toString(),
      notes: json['notes']?.toString(),
      isApproved: json['isApproved'] == true,
      approvedBy: json['approvedBy']?.toString(),
      approvedAt: json['approvedAt']?.toString(),
    );
  }

  bool get isPending => auditStatus == 'PENDING';
  bool get isGhostZero => auditStatus == 'GHOST_ZERO';
  bool get isCounted => auditStatus == 'COUNTED';
  bool get isDamaged => auditStatus == 'DAMAGED';
}

/// ผลลัพธ์รายการตรวจนับสต็อกแบบแบ่งหน้า (Pagination)
class StockAuditItemsPage {
  final int total;
  final int limit;
  final int offset;
  final List<StockAuditItem> items;

  const StockAuditItemsPage({
    required this.total,
    required this.limit,
    required this.offset,
    required this.items,
  });

  factory StockAuditItemsPage.empty({int limit = 50}) {
    return StockAuditItemsPage(
      total: 0,
      limit: limit,
      offset: 0,
      items: const [],
    );
  }
}
