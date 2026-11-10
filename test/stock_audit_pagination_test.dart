import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:s_link/features/pos/screens/stock_audit/stock_audit_count_screen.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> buildMockItem(int idx) {
    return {
      'id': idx,
      'productId': 1000 + idx,
      'barcode': '885000$idx',
      'productName': 'สินค้า Dead Stock #$idx',
      'categoryName': 'ทั่วไป',
      'unitName': 'ชิ้น',
      'systemStock': 10.0,
      'costPrice': 100.0,
      'retailPrice': 150.0,
      'movementStatus': 'Dead Stock (0 บิล ปี 66-69)',
      'actualStock': null,
      'auditStatus': 'PENDING',
      'countedBy': null,
      'countedAt': null,
      'photoUrl': null,
      'notes': null,
      'isApproved': false,
      'approvedBy': null,
      'approvedAt': null,
    };
  }

  group('StockAuditCountScreen pagination (50 items/page)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'pos_api_base_url': 'https://api.example.com',
      });
    });

    test('getStockAuditItemsPage parses total, limit, offset, and items', () async {
      final api = PosApiService();
      api.setClient(MockClient((request) async {
        expect(request.url.path, '/api/v1/stock-audit/items');
        expect(request.url.queryParameters['category'], 'ทั่วไป');
        expect(request.url.queryParameters['limit'], '50');
        expect(request.url.queryParameters['offset'], '50');
        return http.Response(
          jsonEncode({
            'success': true,
            'total': 120,
            'limit': 50,
            'offset': 50,
            'items': List.generate(50, (i) => buildMockItem(51 + i)),
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }));

      final page = await api.getStockAuditItemsPage(
        category: 'ทั่วไป',
        limit: 50,
        offset: 50,
      );
      expect(page.total, 120);
      expect(page.limit, 50);
      expect(page.offset, 50);
      expect(page.items.length, 50);
      expect(page.items.first.id, 51);
      expect(page.items.last.id, 100);
    });

    testWidgets('navigates between pages and resets to page 1 on filter change', (tester) async {
      final requestedOffsets = <int>[];
      PosApiService().setClient(MockClient((request) async {
        final offset = int.parse(request.url.queryParameters['offset'] ?? '0');
        final limit = int.parse(request.url.queryParameters['limit'] ?? '50');
        final status = request.url.queryParameters['status'] ?? 'ALL';
        requestedOffsets.add(offset);

        final total = status == 'PENDING' ? 60 : 120;
        final remaining = (total - offset).clamp(0, limit);
        return http.Response(
          jsonEncode({
            'success': true,
            'total': total,
            'limit': limit,
            'offset': offset,
            'items': List.generate(remaining, (i) => buildMockItem(offset + i + 1)),
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }));

      await tester.pumpWidget(
        const MaterialApp(
          home: StockAuditCountScreen(
            categoryName: 'ทั่วไป',
            initialTotalItems: 120,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requestedOffsets, [0]);
      expect(find.text('หน้า 1 / 3 (1-50 จาก 120)'), findsOneWidget);
      expect(find.text('สินค้า Dead Stock #1'), findsOneWidget);

      await tester.tap(find.text('ถัดไป'));
      await tester.pumpAndSettle();

      expect(requestedOffsets, [0, 50]);
      expect(find.text('หน้า 2 / 3 (51-100 จาก 120)'), findsOneWidget);
      expect(find.text('สินค้า Dead Stock #51'), findsOneWidget);

      await tester.tap(find.text('ยังไม่ได้ตรวจ'));
      await tester.pumpAndSettle();

      expect(requestedOffsets, [0, 50, 0]);
      expect(find.text('หน้า 1 / 2 (1-50 จาก 60)'), findsOneWidget);
    });
  });
}
