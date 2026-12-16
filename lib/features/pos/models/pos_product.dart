import 'package:s_link/utils/barcode_utils.dart';

class PosProductBarcode {
  final String barcode;
  final String unitName;
  final double price;
  final double quantity;

  const PosProductBarcode({
    required this.barcode,
    this.unitName = '',
    this.price = 0.0,
    this.quantity = 1.0,
  });

  factory PosProductBarcode.fromMap(Map<String, dynamic> map) {
    return PosProductBarcode(
      barcode: map['barcode']?.toString().trim() ?? '',
      unitName: map['unitName']?.toString() ?? '',
      price: double.tryParse(map['price']?.toString() ?? '0') ?? 0.0,
      quantity: double.tryParse(map['quantity']?.toString() ?? '1') ?? 1.0,
    );
  }

  Map<String, dynamic> toMap() => {
        'barcode': barcode,
        'unitName': unitName,
        'price': price,
        'quantity': quantity,
      };
}

class PosProduct {
  final int id;
  final String barcode;
  final String name;
  final double retailPrice;
  final double stockQuantity;
  final String? imageUrl;
  final String categoryId; // Keep as string for display compatibility
  final int categoryIdInt; // Numeric category ID for filtering
  final bool isWarehouseItem; // สินค้าส่ง (ต้องเบิกจากหลังร้าน/โกดัง)
  final List<PosProductBarcode> extraBarcodes;
  final String? matchedBarcode;
  // สินค้าแม่/ลูกที่ใช้สต๊อกร่วมกัน (ข้อความพร้อมแสดง)
  final List<String> linkedInfo;

  PosProduct({
    required this.id,
    required this.barcode,
    required this.name,
    required this.retailPrice,
    required this.stockQuantity,
    this.imageUrl,
    this.categoryId = '0',
    this.categoryIdInt = 0,
    this.isWarehouseItem = false,
    this.extraBarcodes = const [],
    this.matchedBarcode,
    this.linkedInfo = const [],
  });

  /// แปลง linkedProducts จาก backend เป็นข้อความ เช่น "1 ลัง = 18 กก."
  static List<String> _parseLinked(Map<String, dynamic> map) {
    final saved = map['linkedInfo'];
    if (saved is List) return saved.map((e) => e.toString()).toList();
    final raw = map['linkedProducts'];
    if (raw is! List) return const [];
    String f(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);
    return raw.whereType<Map>().map((e) {
      final ratio = double.tryParse(e['ratio'].toString()) ?? 0;
      final name = e['name']?.toString() ?? '';
      final unit = e['unit']?.toString() ?? '';
      return e['role'] == 'child'
          ? '1 หน่วยนี้ = ${f(ratio)} $unit ($name)'
          : '$name: 1 $unit = ${f(ratio)} หน่วยนี้';
    }).toList();
  }

  /// Returns true if [rawCode] matches the primary barcode or any extra/legacy
  /// barcode registered in `product_barcode` (with Thai-keyboard scan fix).
  bool matchesBarcode(String rawCode) {
    final normalized = SLinkBarcodeUtils.normalizeBarcodeCandidate(rawCode);
    if (normalized.isEmpty) return false;
    if (barcode.trim() == normalized) return true;
    for (final extra in extraBarcodes) {
      if (extra.barcode.trim() == normalized) return true;
    }
    return false;
  }

  PosProduct copyWith({
    int? id,
    String? barcode,
    String? name,
    double? retailPrice,
    double? stockQuantity,
    String? imageUrl,
    String? categoryId,
    int? categoryIdInt,
    bool? isWarehouseItem,
    List<PosProductBarcode>? extraBarcodes,
    String? matchedBarcode,
    List<String>? linkedInfo,
  }) {
    return PosProduct(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      retailPrice: retailPrice ?? this.retailPrice,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      imageUrl: imageUrl ?? this.imageUrl,
      categoryId: categoryId ?? this.categoryId,
      categoryIdInt: categoryIdInt ?? this.categoryIdInt,
      isWarehouseItem: isWarehouseItem ?? this.isWarehouseItem,
      extraBarcodes: extraBarcodes ?? this.extraBarcodes,
      matchedBarcode: matchedBarcode ?? this.matchedBarcode,
      linkedInfo: linkedInfo ?? this.linkedInfo,
    );
  }

  factory PosProduct.fromMap(Map<String, dynamic> map) {
    final catRaw =
        map['categoryId'] ?? map['category_id'] ?? map['productType'] ?? '0';
    final rawExtras = map['extraBarcodes'];
    final extras = rawExtras is List
        ? rawExtras
            .whereType<Map>()
            .map((e) => PosProductBarcode.fromMap(Map<String, dynamic>.from(e)))
            .where((e) => e.barcode.isNotEmpty)
            .toList()
        : const <PosProductBarcode>[];

    return PosProduct(
      id: int.tryParse(map['id'].toString()) ?? 0,
      barcode: map['barcode']?.toString() ?? '',
      name: map['name']?.toString() ?? 'No Name',
      retailPrice: double.tryParse(map['retailPrice'].toString()) ??
          double.tryParse(
              map['price'].toString()) ?? // API sometimes returns 'price'
          0.0,
      stockQuantity: double.tryParse(map['stockQuantity'].toString()) ?? 0.0,
      imageUrl: map['imageUrl']?.toString(),
      categoryId: catRaw.toString(),
      categoryIdInt: int.tryParse(catRaw.toString()) ?? 0,
      isWarehouseItem: map['isWarehouseItem'] == true ||
          map['isWarehouseItem']?.toString() == '1',
      extraBarcodes: extras,
      matchedBarcode: map['matchedBarcode']?.toString(),
      linkedInfo: _parseLinked(map),
    );
  }

  factory PosProduct.fromJson(Map<String, dynamic> json) =>
      PosProduct.fromMap(json);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'barcode': barcode,
      'name': name,
      'retailPrice': retailPrice,
      'stockQuantity': stockQuantity,
      'imageUrl': imageUrl,
      'categoryId': categoryId,
      'categoryIdInt': categoryIdInt,
      'isWarehouseItem': isWarehouseItem,
      if (extraBarcodes.isNotEmpty)
        'extraBarcodes': extraBarcodes.map((e) => e.toMap()).toList(),
      if (matchedBarcode != null) 'matchedBarcode': matchedBarcode,
      if (linkedInfo.isNotEmpty) 'linkedInfo': linkedInfo,
    };
  }

  Map<String, dynamic> toJson() => toMap();
}
