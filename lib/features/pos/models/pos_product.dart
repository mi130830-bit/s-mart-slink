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
  });

  factory PosProduct.fromMap(Map<String, dynamic> map) {
    final catRaw =
        map['categoryId'] ?? map['category_id'] ?? map['productType'] ?? '0';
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
    };
  }

  Map<String, dynamic> toJson() => toMap();
}
