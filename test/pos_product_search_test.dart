import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/providers/cart_provider.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/utils/barcode_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('S-Link PosProduct barcode & legacy alias simulation', () {
    final p1 = PosProduct.fromMap({
      'id': 6054,
      'barcode': '20000001',
      'name': 'ตาข่ายพลาสติกดำ17mm. ม้วน',
      'retailPrice': 675.0,
      'stockQuantity': 2.43,
      'extraBarcodes': [
        {
          'barcode': '00001',
          'unitName': 'ม้วน',
          'price': 675.0,
          'quantity': 1.0,
        },
      ],
      'matchedBarcode': '00001',
    });

    test('matches both new 8-digit barcode and old 00001 barcode', () {
      expect(p1.matchesBarcode('20000001'), isTrue);
      expect(p1.matchesBarcode('00001'), isTrue);
      expect(p1.matchesBarcode(' 00001 '), isTrue);
      expect(p1.matchesBarcode('00002'), isFalse);
    });

    test('Thai keyboard scan of 00001 (จจจจๅ) normalizes cleanly without breaking Thai words', () {
      expect(SLinkBarcodeUtils.normalizeBarcodeCandidate('จจจจๅ'), '00001');
      expect(SLinkBarcodeUtils.normalizeBarcodeCandidate('ทินเนอร์'), 'ทินเนอร์');
      expect(SLinkBarcodeUtils.normalizeBarcodeCandidate('3ทาง'), '3ทาง');
      expect(p1.matchesBarcode('จจจจๅ'), isTrue);
    });

    test('copyWith and toMap preserve extraBarcodes', () {
      final updated = p1.copyWith(retailPrice: 700.0);
      expect(updated.retailPrice, 700.0);
      expect(updated.extraBarcodes.length, 1);
      expect(updated.extraBarcodes.first.barcode, '00001');

      final roundTrip = PosProduct.fromMap(updated.toMap());
      expect(roundTrip.extraBarcodes.length, 1);
      expect(roundTrip.extraBarcodes.first.barcode, '00001');
    });

    test('End-to-end simulation: scanning 00001 hits API, matches extraBarcode, and adds 20000001 to CartProvider', () async {
      SharedPreferences.setMockInitialValues({
        'pos_api_base_url': 'https://api.example.com',
      });
      final api = PosApiService();
      api.setClient(MockClient((request) async {
        expect(request.url.path, '/api/v1/products/search');
        expect(request.url.queryParameters['q'], '00001');
        return http.Response(
          jsonEncode([
            {
              'id': 6054,
              'barcode': '20000001',
              'name': 'ตาข่ายพลาสติกดำ17mm. ม้วน',
              'retailPrice': 675.0,
              'stockQuantity': 2.43,
              'extraBarcodes': [
                {
                  'barcode': '00001',
                  'unitName': 'ม้วน',
                  'price': 675.0,
                  'quantity': 1.0,
                },
              ],
              'matchedBarcode': '00001',
            },
            {
              'id': 9991,
              'barcode': '200000010',
              'name': 'สินค้าอื่นที่มีเลข 00001',
              'retailPrice': 10.0,
              'stockQuantity': 5.0,
              'extraBarcodes': <Map<String, dynamic>>[],
            },
          ]),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }));

      final repo = PosRepository();
      final results = await repo.getAllProducts(searchTerm: '00001');
      final exactMatches = results.where((p) => p.matchesBarcode('00001')).toList();
      expect(exactMatches.length, 1);
      expect(exactMatches.first.barcode, '20000001');

      final cart = CartProvider();
      cart.addItem(exactMatches.first);
      expect(cart.itemCount, 1);
      expect(cart.items.first.product.id, 6054);
      expect(cart.items.first.product.barcode, '20000001');
      expect(cart.totalAmount, 675.0);
    });
  });
}
