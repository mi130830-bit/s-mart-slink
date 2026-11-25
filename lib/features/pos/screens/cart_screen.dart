import 'package:s_link/utils/snackbar_utils.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/pos/models/pos_customer.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/providers/cart_provider.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/screens/payment_screen.dart';
import 'package:s_link/features/pos/widgets/customer_search_dialog.dart';
import 'package:s_link/features/pos/screens/scanner_screen.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final PosRepository _repo = PosRepository();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  Timer? _debounceTimer;

  bool _isSearching = false;
  List<PosProduct> _searchResults = [];
  String? _searchError;

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final text = query.trim();
    if (text.isEmpty) {
      setState(() {
        _searchResults = [];
        _searchError = null;
        _isSearching = false;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _executeSearch(text, isAuto: true);
    });
  }

  Future<void> _executeSearch(String term, {bool isAuto = false}) async {
    _debounceTimer?.cancel();
    final query = term.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _searchError = null;
    });

    try {
      final results = await _repo.getAllProducts(searchTerm: query);
      if (!mounted) return;

      if (results.isEmpty) {
        setState(() {
          _searchResults = [];
          _searchError = 'ไม่พบสินค้า "$query"';
          _isSearching = false;
        });
      } else {
        // หากส่งมาจากการกด Enter / สแกนบาร์โค้ด และพบบาร์โค้ดตรงเป๊ะ (รวมรหัสเดิม/รหัสรอง)
        if (!isAuto) {
          final exactMatches =
              results.where((p) => p.matchesBarcode(query)).toList();
          if (exactMatches.isNotEmpty) {
            final exact = exactMatches.first;
            context.read<CartProvider>().addItem(exact);
            _resetSearch();
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            SnackbarUtils.showLeft(context, 'เพิ่ม ${exact.name} แล้ว');
            return;
          }
        }

        setState(() {
          _searchResults = results;
          _searchError = null;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _searchError = 'เกิดข้อผิดพลาด: $e';
          _isSearching = false;
        });
      }
    }
  }

  void _resetSearch() {
    _debounceTimer?.cancel();
    _searchController.clear();
    setState(() {
      _searchResults = [];
      _searchError = null;
      _isSearching = false;
    });
    _searchFocus.requestFocus();
  }

  void _addProductToCart(PosProduct product) {
    context.read<CartProvider>().addItem(product);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    SnackbarUtils.showLeft(context, 'เพิ่ม ${product.name} ในตะกร้าแล้ว');
  }

  double _getCartQuantity(CartProvider cart, int productId) {
    for (final item in cart.items) {
      if (item.product.id == productId) return item.quantity;
    }
    return 0.0;
  }

  void _showCustomerSearchDialog() {
    showDialog(
      context: context,
      builder: (ctx) => CustomerSearchDialog(repo: _repo),
    ).then((result) {
      if (!mounted) return;
      if (result != null && result is PosCustomer) {
        context.read<CartProvider>().setCustomer(result);
      } else if (result == 'CLEAR') {
        context.read<CartProvider>().setCustomer(null);
      }
    });
  }

  Future<void> _openScanner() async {
    final barcode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (barcode != null && barcode.isNotEmpty) {
      _searchController.text = barcode;
      _executeSearch(barcode, isAuto: false);
    }
  }

  Future<void> _showEditQuantityDialog(dynamic item) async {
    // Format: 1.0 -> 1, 1.5 -> 1.5
    final String initialText = item.quantity % 1 == 0
        ? item.quantity.toInt().toString()
        : item.quantity.toString();

    final TextEditingController qtyCtrl =
        TextEditingController(text: initialText);
    final FocusNode focusNode = FocusNode();

    // Select all text when the dialog is shown
    // We delay slightly to ensure the text field is rendered and focused
    Future.delayed(const Duration(milliseconds: 50), () {
      if (focusNode.hasFocus) {
        qtyCtrl.selection =
            TextSelection(baseOffset: 0, extentOffset: qtyCtrl.text.length);
      }
    });

    final val = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('แก้ไขจำนวน: ${item.product.name}'),
        content: TextField(
          controller: qtyCtrl,
          focusNode: focusNode,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'จำนวน (Quantity)',
            border: OutlineInputBorder(),
            suffixText: 'ชิ้น',
          ),
          onSubmitted: (val) {
            Navigator.of(ctx).pop(val);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop(qtyCtrl.text);
            },
            child: const Text('ตกลง'),
          ),
        ],
      ),
    );
    qtyCtrl.dispose();
    focusNode.dispose();

    if (val != null && val.toString().isNotEmpty) {
      final double? newQty = double.tryParse(val);
      if (newQty != null && newQty > 0) {
        if (!mounted) return;
        context.read<CartProvider>().updateQuantity(item.product.id, newQty);
      }
    }
  }

  Widget _buildSearchResultsList(CartProvider cart) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'พบสินค้า ${_searchResults.length} รายการ (แตะเพื่อเพิ่มในตะกร้า):',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade700,
                ),
              ),
              TextButton.icon(
                onPressed: _resetSearch,
                icon: const Icon(Icons.close, size: 16),
                label: const Text('ดูตะกร้า', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _searchResults.length,
            itemBuilder: (context, index) {
              final p = _searchResults[index];
              final inCartQty = _getCartQuantity(cart, p.id);

              return Card(
                elevation: 1.5,
                margin: const EdgeInsets.symmetric(vertical: 4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: inCartQty > 0
                      ? BorderSide(
                          color: Theme.of(context).primaryColor, width: 1.5)
                      : BorderSide(color: Colors.grey.shade200),
                ),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  leading: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: p.imageUrl?.isNotEmpty == true
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              p.imageUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.inventory_2, color: Colors.grey),
                            ),
                          )
                        : const Icon(Icons.inventory_2, color: Colors.grey),
                  ),
                  title: Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  subtitle: Row(
                    children: [
                      Text(
                        'Barcode: ${p.barcode.isNotEmpty ? p.barcode : "-"}',
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'สต็อก: ${p.stockQuantity.toStringAsFixed(p.stockQuantity.truncateToDouble() == p.stockQuantity ? 0 : 1)}',
                        style: TextStyle(
                          color: p.stockQuantity > 0
                              ? Colors.blue.shade700
                              : Colors.red.shade700,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '฿${p.retailPrice.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade700,
                            ),
                          ),
                          if (inCartQty > 0)
                            Container(
                              margin: const EdgeInsets.only(top: 2),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(4),
                                border:
                                    Border.all(color: Colors.green.shade300),
                              ),
                              child: Text(
                                'ในตะกร้า: ${inCartQty.toStringAsFixed(inCartQty.truncateToDouble() == inCartQty ? 0 : 1)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        icon: const Icon(Icons.add_shopping_cart, size: 20),
                        tooltip: 'เพิ่มลงตะกร้า',
                        style: IconButton.styleFrom(
                          backgroundColor: Theme.of(context).primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.all(8),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _addProductToCart(p),
                      ),
                    ],
                  ),
                  onTap: () => _addProductToCart(p),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final customer = cart.customer;
    final bool isTablet = MediaQuery.of(context).size.shortestSide > 600;
    final bool hasSearchQuery = _searchController.text.trim().isNotEmpty;

    return PopScope(
      canPop: !hasSearchQuery,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _resetSearch();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ตะกร้าสินค้า (Cart)'),
          backgroundColor: Theme.of(context).primaryColor,
          foregroundColor: Colors.white,
          actions: [
            if (hasSearchQuery)
              IconButton(
                icon: const Icon(Icons.clear_all),
                tooltip: 'ล้างการค้นหา',
                onPressed: _resetSearch,
              )
            else if (cart.items.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_sweep_outlined),
                tooltip: 'ล้างตะกร้า',
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('ยืนยันล้างตะกร้า'),
                      content: const Text(
                          'ต้องการลบสินค้าทั้งหมดออกจากตะกร้าใช่หรือไม่?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('ยกเลิก'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('ล้างตะกร้า'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true) {
                    cart.clear();
                  }
                },
              ),
          ],
        ),
        body: Column(
          children: [
            // 1. Customer Selection
            Card(
              margin: const EdgeInsets.all(8),
              color: customer != null ? Colors.green.shade50 : Colors.white,
              elevation: 2,
              child: ListTile(
                visualDensity:
                    isTablet ? VisualDensity.compact : VisualDensity.standard,
                leading: Icon(Icons.person,
                    color: customer != null ? Colors.green : Colors.grey),
                title: Text(
                  customer != null ? customer.name : 'ลูกค้าทั่วไป (General)',
                  style: TextStyle(
                      fontWeight: customer != null
                          ? FontWeight.bold
                          : FontWeight.normal),
                ),
                subtitle:
                    customer != null ? Text(customer.phoneNumber ?? '-') : null,
                trailing: const Icon(Icons.search),
                onTap: _showCustomerSearchDialog,
              ),
            ),

            // 2. Live Search & Barcode Bar (เหมือนหน้าเช็คราคา)
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocus,
                decoration: InputDecoration(
                  labelText: 'สแกนบาร์โค้ด หรือ พิมพ์ชื่อสินค้า',
                  hintText: 'เช่น ปูนเสือ, วงบ่อ, ตะปู, รหัสบาร์โค้ด...',
                  prefixIcon: Icon(Icons.search,
                      color: Theme.of(context).primaryColor),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_searchController.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear),
                          tooltip: 'ล้างข้อความ',
                          onPressed: _resetSearch,
                        ),
                      IconButton(
                        icon: Icon(Icons.search,
                            color: Theme.of(context).primaryColor),
                        tooltip: 'ค้นหา',
                        onPressed: () =>
                            _executeSearch(_searchController.text, isAuto: false),
                      ),
                      IconButton(
                        icon: Icon(Icons.qr_code_scanner,
                            color: Theme.of(context).primaryColor),
                        tooltip: 'สแกนบาร์โค้ด',
                        onPressed: _openScanner,
                      ),
                    ],
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Theme.of(context).primaryColor,
                      width: 2,
                    ),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
                textInputAction: TextInputAction.search,
                onChanged: _onSearchChanged,
                onSubmitted: (value) => _executeSearch(value, isAuto: false),
              ),
            ),

            // 3. Content Area: Search Results OR Cart Items
            Expanded(
              child: hasSearchQuery
                  ? (_isSearching
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              CircularProgressIndicator(
                                  color: Theme.of(context).primaryColor),
                              const SizedBox(height: 12),
                              const Text('กำลังค้นหาสินค้า...',
                                  style: TextStyle(color: Colors.grey)),
                            ],
                          ),
                        )
                      : (_searchError != null
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.search_off,
                                      size: 64, color: Colors.red.shade300),
                                  const SizedBox(height: 12),
                                  Text(
                                    _searchError!,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        color: Colors.red,
                                        fontWeight: FontWeight.bold),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  ElevatedButton.icon(
                                    onPressed: _resetSearch,
                                    icon: const Icon(Icons.refresh),
                                    label: const Text('ลองค้นหาใหม่'),
                                  ),
                                ],
                              ),
                            )
                          : (_searchResults.isNotEmpty
                              ? _buildSearchResultsList(cart)
                              : const Center(
                                  child: Text('ไม่พบสินค้า',
                                      style: TextStyle(color: Colors.grey)),
                                ))))
                  : (cart.items.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.shopping_cart_outlined,
                                  size: 64, color: Colors.grey),
                              SizedBox(height: 16),
                              Text('ไม่มีสินค้าในตะกร้า',
                                  style: TextStyle(
                                      fontSize: 18, color: Colors.grey)),
                              SizedBox(height: 8),
                              Text(
                                  'พิมพ์ชื่อหรือสแกนบาร์โค้ดด้านบนเพื่อเพิ่มสินค้า',
                                  style: TextStyle(
                                      fontSize: 14, color: Colors.grey)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: cart.items.length,
                          separatorBuilder: (ctx, i) => const Divider(),
                          itemBuilder: (ctx, i) {
                            final item = cart.items[i];
                            return ListTile(
                              visualDensity: isTablet
                                  ? VisualDensity.compact
                                  : VisualDensity.standard,
                              contentPadding: EdgeInsets.zero,
                              leading: Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: item.product.imageUrl?.isNotEmpty == true
                                    ? Image.network(item.product.imageUrl!,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(Icons.broken_image))
                                    : const Icon(Icons.inventory,
                                        color: Colors.grey),
                              ),
                              title: Text(item.product.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Row(
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline),
                                    onPressed: () {
                                      if (item.quantity > 1) {
                                        cart.updateQuantity(
                                            item.product.id, item.quantity - 1);
                                      }
                                    },
                                    iconSize: 20,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                  InkWell(
                                    onTap: () => _showEditQuantityDialog(item),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12.0, vertical: 4),
                                      child: Text(
                                        item.quantity % 1 == 0
                                            ? item.quantity.toInt().toString()
                                            : item.quantity.toString(),
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            decoration:
                                                TextDecoration.underline),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: () {
                                      cart.updateQuantity(
                                          item.product.id, item.quantity + 1);
                                    },
                                    iconSize: 20,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '฿${(item.quantity * item.product.retailPrice).toStringAsFixed(2)}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16),
                                      ),
                                      Text(
                                        '@ ${item.product.retailPrice.toStringAsFixed(0)}',
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    icon: const Icon(Icons.delete,
                                        color: Colors.red),
                                    onPressed: () {
                                      cart.removeItem(item.product.id);
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        )),
            ),
          ],
        ),
        bottomNavigationBar: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -5),
              )
            ],
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('ยอดรวมทั้งหมด',
                        style:
                            TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('฿${cart.totalAmount.toStringAsFixed(2)}',
                        style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).primaryColor)),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: cart.itemCount == 0
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const PaymentScreen()),
                            ).then((result) {
                              if (!context.mounted) return;
                              if (result == true) {
                                Navigator.pop(context, true); // Success, go back
                              }
                            });
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).primaryColor,
                      foregroundColor: Colors.white,
                      textStyle: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    child: const Text('ชำระเงิน (Checkout)'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
