class SalesOrderSummary {
  final int totalOrders;
  final double totalSalesAmount;

  SalesOrderSummary({
    required this.totalOrders,
    required this.totalSalesAmount,
  });

  factory SalesOrderSummary.fromJson(Map<String, dynamic> json) {
    return SalesOrderSummary(
      totalOrders: int.tryParse(json['totalOrders']?.toString() ?? '0') ?? 0,
      totalSalesAmount: double.tryParse(json['totalSalesAmount']?.toString() ?? '0') ?? 0.0,
    );
  }
}

class SalesOrderHeader {
  final int id;
  final int? customerId;
  final double total;
  final double discount;
  final double grandTotal;
  final String paymentMethod;
  final double received;
  final double changeAmount;
  final String status;
  final String deliveryType;
  final String? note;
  final String createdAt;
  final String customerName;
  final String? customerPhone;
  final String? customerAddress;
  final String? customerShippingAddress;
  final String cashierName;
  final int itemCount;
  final String deliveryJobStatus;
  final String? salesChannel;

  SalesOrderHeader({
    required this.id,
    this.customerId,
    required this.total,
    required this.discount,
    required this.grandTotal,
    required this.paymentMethod,
    required this.received,
    required this.changeAmount,
    required this.status,
    required this.deliveryType,
    this.note,
    required this.createdAt,
    required this.customerName,
    this.customerPhone,
    this.customerAddress,
    this.customerShippingAddress,
    required this.cashierName,
    required this.itemCount,
    required this.deliveryJobStatus,
    this.salesChannel,
  });

  factory SalesOrderHeader.fromJson(Map<String, dynamic> json) {
    return SalesOrderHeader(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      customerId: int.tryParse(json['customerId']?.toString() ?? ''),
      total: double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      discount: double.tryParse(json['discount']?.toString() ?? '0') ?? 0.0,
      grandTotal: double.tryParse(json['grandTotal']?.toString() ?? '0') ?? 0.0,
      paymentMethod: json['paymentMethod']?.toString() ?? 'CASH',
      received: double.tryParse(json['received']?.toString() ?? '0') ?? 0.0,
      changeAmount: double.tryParse(json['changeAmount']?.toString() ?? '0') ?? 0.0,
      status: json['status']?.toString() ?? 'COMPLETED',
      deliveryType: json['deliveryType']?.toString() ?? 'PICKUP',
      note: json['note']?.toString(),
      createdAt: json['createdAt']?.toString() ?? '',
      customerName: json['customerName']?.toString() ?? 'ลูกค้าทั่วไป',
      customerPhone: json['customerPhone']?.toString(),
      customerAddress: json['customerAddress']?.toString(),
      customerShippingAddress: json['customerShippingAddress']?.toString(),
      cashierName: json['cashierName']?.toString() ?? 'แคชเชียร์',
      itemCount: int.tryParse(json['itemCount']?.toString() ?? '0') ?? 0,
      deliveryJobStatus: json['deliveryJobStatus']?.toString() ?? 'NO_DELIVERY',
      salesChannel: json['salesChannel']?.toString(),
    );
  }
}

class SalesOrderItem {
  final int id;
  final int orderId;
  final int productId;
  final String productName;
  final double quantity;
  final double price;
  final double discount;
  final double total;
  final double conversionFactor;
  final String unit;

  SalesOrderItem({
    required this.id,
    required this.orderId,
    required this.productId,
    required this.productName,
    required this.quantity,
    required this.price,
    required this.discount,
    required this.total,
    required this.conversionFactor,
    required this.unit,
  });

  factory SalesOrderItem.fromJson(Map<String, dynamic> json) {
    return SalesOrderItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      orderId: int.tryParse(json['orderId']?.toString() ?? '0') ?? 0,
      productId: int.tryParse(json['productId']?.toString() ?? '0') ?? 0,
      productName: json['productName']?.toString() ?? '',
      quantity: double.tryParse(json['quantity']?.toString() ?? '0') ?? 0.0,
      price: double.tryParse(json['price']?.toString() ?? '0') ?? 0.0,
      discount: double.tryParse(json['discount']?.toString() ?? '0') ?? 0.0,
      total: double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      conversionFactor: double.tryParse(json['conversionFactor']?.toString() ?? '1') ?? 1.0,
      unit: json['unit']?.toString() ?? 'ชิ้น',
    );
  }
}

class SalesOrderPayment {
  final int id;
  final String paymentMethod;
  final double amount;
  final String createdAt;

  SalesOrderPayment({
    required this.id,
    required this.paymentMethod,
    required this.amount,
    required this.createdAt,
  });

  factory SalesOrderPayment.fromJson(Map<String, dynamic> json) {
    return SalesOrderPayment(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      paymentMethod: json['paymentMethod']?.toString() ?? '',
      amount: double.tryParse(json['amount']?.toString() ?? '0') ?? 0.0,
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

class SalesOrderDeliveryInfo {
  final int orderId;
  final String? firebaseJobId;
  final String deliveryStatus;
  final String jobType;

  SalesOrderDeliveryInfo({
    required this.orderId,
    this.firebaseJobId,
    required this.deliveryStatus,
    required this.jobType,
  });

  factory SalesOrderDeliveryInfo.fromJson(Map<String, dynamic> json) {
    return SalesOrderDeliveryInfo(
      orderId: int.tryParse(json['orderId']?.toString() ?? '0') ?? 0,
      firebaseJobId: json['firebaseJobId']?.toString(),
      deliveryStatus: json['deliveryStatus']?.toString() ?? '',
      jobType: json['jobType']?.toString() ?? '',
    );
  }
}

class SalesOrderDetail {
  final SalesOrderHeader order;
  final List<SalesOrderItem> items;
  final List<SalesOrderPayment> payments;
  final SalesOrderDeliveryInfo? delivery;

  SalesOrderDetail({
    required this.order,
    required this.items,
    required this.payments,
    this.delivery,
  });

  factory SalesOrderDetail.fromJson(Map<String, dynamic> json) {
    return SalesOrderDetail(
      order: SalesOrderHeader.fromJson(json['order'] as Map<String, dynamic>),
      items: (json['items'] as List<dynamic>?)
              ?.map((i) => SalesOrderItem.fromJson(i as Map<String, dynamic>))
              .toList() ??
          [],
      payments: (json['payments'] as List<dynamic>?)
              ?.map((p) => SalesOrderPayment.fromJson(p as Map<String, dynamic>))
              .toList() ??
          [],
      delivery: json['delivery'] != null
          ? SalesOrderDeliveryInfo.fromJson(json['delivery'] as Map<String, dynamic>)
          : null,
    );
  }
}
