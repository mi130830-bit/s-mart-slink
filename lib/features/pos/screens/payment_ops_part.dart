part of 'payment_screen.dart';

extension _PaymentOpsExt on _PaymentScreenState {
  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    String? promptPayId = prefs.getString('promptpay_id');
    final autoPrint = prefs.getBool('auto_print_receipt') ?? true;

    // 1️⃣ ดึงจาก POS Server API เป็น Single Source of Truth
    try {
      final config = await PosApiService().getPaymentConfig();
      if (config != null &&
          config['promptpay_id'] != null &&
          config['promptpay_id'].toString().trim().isNotEmpty) {
        promptPayId = config['promptpay_id'].toString().trim();
      }
    } catch (_) {}

    // 2️⃣ Fallback: ถ้ายังไม่มี ให้ใช้เบอร์พร้อมเพย์มาตรฐานของร้าน (0622388730)
    if (promptPayId == null || promptPayId.isEmpty) {
      promptPayId = '0622388730';
    }

    if (!mounted) return;

    _applyState(() {
      _promptPayId = promptPayId;
      _shouldPrint = autoPrint;
      if (_promptPayId != null && _promptPayId!.isNotEmpty) {
        final total = context.read<CartProvider>().totalAmount;
        try {
          _qrPayload =
              PromptPayHelper.generatePayload(_promptPayId!, amount: total);
        } catch (e) {
          debugPrint('Error generating PromptPay payload: $e');
        }
      }
    });
  }

  void _updateReceived(String value) {
    _applyState(() {
      _receivedAmount = double.tryParse(value) ?? 0.0;
    });
  }

  void _onQuickCash(double amount) {
    _applyState(() {
      _receivedAmount = amount;
      _cashController.text = amount.toStringAsFixed(0);
    });
  }

  Future<void> _loadQuote({bool applyMax = false}) async {
    final cart = context.read<CartProvider>();
    if (cart.customer == null) {
      SnackbarUtils.showLeft(context, 'กรุณาเลือกลูกค้าก่อนตรวจสอบแต้ม');
      return;
    }
    if (applyMax && _couponCode.isNotEmpty) {
      _applyState(() {
        _couponController.clear();
        _checkoutRequestId = null;
      });
    }
    _applyState(() => _quoteLoading = true);
    try {
      final result = await _repo.getAuthoritativeCheckoutQuote(
        customerId: cart.customer!.id,
        items: cart.items
            .map((item) => {
                  'productId': item.product.id,
                  'quantity': item.quantity,
                })
            .toList(),
        pointsUsed: _pointsUsed,
        couponCode: _couponCode.isEmpty ? null : _couponCode,
      );
      if (!mounted) return;
      final max = int.tryParse(result['maxRedeemable']?.toString() ?? '') ?? 0;
      _applyState(() {
        _quoteMaxPoints = max;
        _quoteAvailablePoints =
            int.tryParse(result['availablePoints']?.toString() ?? '') ?? 0;
        if (applyMax) {
          _pointsController.text = max.toString();
          _checkoutRequestId = null;
        }
      });
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'ตรวจสอบสิทธิ์แต้มไม่สำเร็จ: $e',
            isError: true);
      }
    } finally {
      if (mounted) _applyState(() => _quoteLoading = false);
    }
  }

  Future<void> _processPayment() async {
    final cart = context.read<CartProvider>();
    final total = cart.totalAmount;

    if (_usesBenefit && cart.customer == null) {
      SnackbarUtils.showLeft(context, 'กรุณาเลือกลูกค้าก่อนใช้แต้มหรือคูปอง');
      return;
    }
    if (_usesBenefit && _paymentMethod != 'CASH') {
      SnackbarUtils.showLeft(context,
          'สิทธิ์แต้มและคูปองใช้กับเงินสดเท่านั้นในตอนนี้ เพื่อให้ยอด QR/เครดิตไม่คลาดเคลื่อน');
      return;
    }

    // Validation
    if (_paymentMethod == 'CASH' && !_usesBenefit && _receivedAmount < total) {
      if (!mounted) return;
      SnackbarUtils.showLeft(
          context, 'ยอดเงินรับไม่เพียงพอ (Insufficient Cash)');
      return;
    }

    // CREDIT requires a customer
    if (_paymentMethod == 'CREDIT' && cart.customer == null) {
      if (!mounted) return;
      SnackbarUtils.showLeft(
          context, 'การขายสินเชื่อต้องระบุลูกค้า (Select customer first)');
      return;
    }

    // New Validation: Delivery requires Customer
    if (_isDelivery && cart.customer == null) {
      if (!mounted) return;
      SnackbarUtils.showLeft(context,
          'การส่งของด่วนต้องระบุลูกค้า (Please select customer for delivery)');
      return; // Stop here, do not create order
    }

    _applyState(() => _isLoading = true);

    try {
      // 1. Prepare Note
      String note = '';
      if (_isDelivery) {
        note = 'DELIVERY_REQ'; // Key for backend to trigger delivery workflow
      }

      // 2. Prepare items. Benefit checkout deliberately sends raw IDs/qty only.
      final items = cart.items.map((item) {
        return {
          'productId': item.product.id,
          'productName': item.product.name,
          'quantity': item.quantity,
          'price': item.product.retailPrice,
          'costPrice': 0.0, // Should come from product ideally
          'discount': 0.0, // ✅ Fix: Send discount 0 to prevent backend error
          'total':
              (item.product.retailPrice * item.quantity), // ✅ Fix: Send total
        };
      }).toList();

      // 3. Create Order
      int orderId;
      double completedGrandTotal = total;
      if (_usesBenefit) {
        _checkoutRequestId ??= const Uuid().v4();
        final rawItems = cart.items
            .map((item) => {
                  'productId': item.product.id,
                  'quantity': item.quantity,
                })
            .toList();
        final result = await _repo.createAuthoritativeCheckout(
          clientRequestId: _checkoutRequestId!,
          items: rawItems,
          customerId: cart.customer?.id,
          paymentMethod: _paymentMethod,
          receivedAmount: _receivedAmount,
          pointsUsed: _pointsUsed,
          couponCode: _couponCode.isEmpty ? null : _couponCode,
        );
        orderId = int.tryParse(result['orderId']?.toString() ?? '') ?? 0;
        completedGrandTotal =
            double.tryParse(result['grandTotal']?.toString() ?? '') ?? total;
        _receivedAmount =
            double.tryParse(result['received']?.toString() ?? '') ??
                _receivedAmount;
        final change = double.tryParse(result['change']?.toString() ?? '') ?? 0;
        if (mounted) {
          SnackbarUtils.showLeft(context,
              'ยอดสุทธิจาก POS ฿${completedGrandTotal.toStringAsFixed(2)} • เงินทอน ฿${change.toStringAsFixed(2)}');
        }
      } else {
        _checkoutRequestId ??= const Uuid().v4();
        final currentUid = int.tryParse(
            context.read<AuthenticationProvider>().currentUser?.uid ?? '');
        orderId = await _repo.createOrder(
          totalAmount: total,
          items: items,
          customerId: cart.customer?.id,
          paymentMethod: _paymentMethod,
          note: note.isNotEmpty ? note : null,
          userId: currentUid,
          idempotencyKey: _checkoutRequestId,
        );
      }

      if (orderId > 0) {
        if (!mounted) return;

        // Success Order
        final cartProvider = context.read<CartProvider>();
        // Check for Delivery Job Creation
        if (_isDelivery) {
          try {
            final currentUser =
                context.read<AuthenticationProvider>().currentUser;
            final posCustomer = cartProvider.customer!;

            // Create Job Items & Details Summary
            final jobItems = cart.items.map((cartItem) {
              return JobItem(
                name: cartItem.product.name,
                qty: cartItem.quantity,
                price: cartItem.product.retailPrice,
                total: cartItem.product.retailPrice * cartItem.quantity,
                location: '', // No location info available in PosProduct
                isWarehouse: false, // Default to Shop Front for Mobile POS
              );
            }).toList();

            final jobDetails = jobItems
                .map((item) => '- ${item.name} x${item.qty.toStringAsFixed(0)}')
                .join('\n');

            // Create Job
            final newJob = Job(
              id: 'temp', // Firestore generates ID
              localOrderId: orderId,
              status: 'pending', // Waiting for driver
              jobType: 'delivery',
              customerId: posCustomer.id.toString(),
              customer: Customer(
                name: posCustomer.name,
                address: posCustomer.address ?? 'ไม่ระบุที่อยู่',
                phoneNumber: posCustomer.phoneNumber ?? '-',
                lineUserId: posCustomer.lineUserId, // ✅ Pass LineUserID
              ),
              createdBy: currentUser?.uid ?? 'POS_USER',
              createdAt: DateTime.now(),
              deliveryTeam: [],
              items: jobItems, // ✅ Pass items
              details: jobDetails, // ✅ Pass details text summary
              paymentMethod:
                  _paymentMethod, // บอกให้คนขับรู้ว่าลูกค้าจ่ายแบบไหนมาแล้ว
              price: _paymentMethod == 'CREDIT'
                  ? completedGrandTotal
                  : 0.0, // สินเชื่อต้องเก็บปลายทาง (COD)
            );

            await context.read<JobProvider>().createNewJob(newJob);

            if (!mounted) return;

            // Trigger Line Notification (Fire & Forget)
            if (posCustomer.lineUserId != null &&
                posCustomer.lineUserId!.isNotEmpty) {
              final msg =
                  '🛒 ร้าน ส.บริการ ท่าข้าม ได้รับรายการสั่งซื้อของท่านแล้ว (#$orderId) \nกำลังดำเนินการจัดเตรียมสินค้าครับ... \n(เมื่อรถออกจากร้าน จะมีข้อความแจ้งเตือนอีกครั้งครับ)';
              // Use API Service directly
              PosApiService().sendLineMessage(posCustomer.lineUserId!, msg);
            }
          } catch (e) {
            if (!mounted) return;
            SnackbarUtils.showLeft(context, 'สร้างงานส่งของล้มเหลว: $e',
                isError: true);
          }
        }

        // ✅ Clear Cart
        cartProvider.clear();
        _checkoutRequestId = null;

        // ✅ Show Success Dialog with Print Option
        if (!mounted) return;
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => PaymentSuccessDialog(
            orderId: orderId,
            autoPrint: _shouldPrint,
            isDelivery: _isDelivery,
            paymentMethod: _paymentMethod,
            onContinue: () => Navigator.of(ctx).pop(),
          ),
        );
        if (mounted) Navigator.pop(context, true);
      } else {
        throw Exception('Order ID returned 0'); // Simplified Check
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) _applyState(() => _isLoading = false);
    }
  }

}
