import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:s_link/core/database/local_db_service.dart';
import 'package:s_link/core/services/master_data_service.dart';
import 'package:s_link/core/utils/jwt_token_helper.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

String _fakeJwt(String role) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final payload = base64Url.encode(
    utf8.encode(jsonEncode({'id': 9, 'role': role, 'type': 'access'})),
  );
  return '$header.$payload.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  group('S-Link End-to-End Real Workflow Simulations', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'pos_api_base_url': 'https://api.example.com',
        'jwt_token': _fakeJwt('CASHIER'),
      });
    });

    test('JWT decode & role parser separate PENDING, UNKNOWN, and CASHIER/OFFICE accurately', () {
      UserRole roleFromJwt(String role) => JwtTokenHelper.parseRole(
        JwtTokenHelper.decodePayload(_fakeJwt(role))?['role']?.toString(),
      );
      expect(roleFromJwt('PENDING'), UserRole.pending);
      expect(roleFromJwt('INTERN'), UserRole.unknown);
      expect(roleFromJwt('CASHIER'), UserRole.requester);
      expect(roleFromJwt('OFFICE'), UserRole.requester);
      expect(roleFromJwt('REQUESTER'), UserRole.requester);
      expect(roleFromJwt('DRIVER'), UserRole.driver);
      expect(roleFromJwt('HR'), UserRole.hr);
      expect(roleFromJwt('GAS_STATION'), UserRole.gasStation);
    });

    test('Walk-in yard pickup & pending QR payment status rules match POS Master', () {
      final walkInJob = Job(
        id: 'j1',
        customer: const Customer(
          name: 'ลูกค้า ทั่วไป (Walk-in)',
          phoneNumber: '',
          address: 'รับหน้าร้าน',
        ),
        createdBy: 'cashier1',
        paymentMethod: 'paid',
        jobType: 'delivery',
        status: 'pending',
        price: 0,
        createdAt: DateTime(2026, 12, 7),
        items: const [],
        deliveryTeam: const [],
      );
      expect(walkInJob.isYardPickup, isTrue);
      expect(walkInJob.isPaid, isTrue);

      final unpaidTransferJob = Job(
        id: 'j2',
        customer: const Customer(
          name: 'ช่างเอก ท่าข้าม',
          phoneNumber: '0811112222',
          address: 'ม.5 ท่าข้าม',
        ),
        createdBy: 'cashier1',
        paymentMethod: 'transfer',
        jobType: 'delivery',
        status: 'pending',
        price: 1500,
        createdAt: DateTime(2026, 12, 7),
        items: const [],
        deliveryTeam: const [],
      );
      expect(unpaidTransferJob.isYardPickup, isFalse);
      expect(unpaidTransferJob.isPaid, isFalse);
    });

    test('COD settlement handles 409 alreadySettled true/false and split MIXED payload', () async {
      final api = PosApiService();

      // 409 alreadySettled: true -> alreadySettled reported cleanly
      api.setClient(
        MockClient((_) async => http.Response(jsonEncode({'alreadySettled': true}), 409)),
      );
      final settledRes = await api.payCodDebtDetailed(
        customerId: '12',
        orderId: 500,
        amount: 1000,
        jobId: 'job_1',
        driverId: '9',
      );
      expect(settledRes.success, isFalse);
      expect(settledRes.alreadySettled, isTrue);

      // 409 alreadySettled: false -> not falsely treated as settled
      api.setClient(
        MockClient(
          (_) async => http.Response(
            jsonEncode({'alreadySettled': false, 'error': 'Overpayment'}),
            409,
          ),
        ),
      );
      final overpayRes = await api.payCodDebtDetailed(
        customerId: '12',
        orderId: 500,
        amount: 1000,
        jobId: 'job_2',
        driverId: '9',
      );
      expect(overpayRes.success, isFalse);
      expect(overpayRes.alreadySettled, isFalse);

      // Split Cash + Transfer payload -> MIXED + transferAmount
      Map<String, dynamic>? capturedBody;
      api.setClient(
        MockClient((request) async {
          capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(jsonEncode({'success': true}), 200);
        }),
      );
      final splitRes = await api.payCodDebtDetailed(
        customerId: '12',
        orderId: 501,
        amount: 1000,
        transferAmount: 650,
        paymentMethod: 'MIXED',
        jobId: 'job_3',
        driverId: '9',
      );
      expect(splitRes.success, isTrue);
      expect(capturedBody?['paymentMethod'], 'MIXED');
      expect(capturedBody?['transferAmount'], 650.0);
      expect(capturedBody?['amount'], 1000.0);
    });

    test('MasterDataService.getDeliverersOnce reads POS SQL /employees/drivers first', () async {
      PosApiService().setClient(
        MockClient((req) async {
          if (req.url.path.endsWith('/employees/drivers')) {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'drivers': [
                    {'id': 20, 'employee_id': 5, 'name': 'สมปอง'},
                    {'id': 10, 'employee_id': 2, 'name': 'ก้องภพ'},
                  ],
                }),
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }
          return http.Response('Not Found', 404);
        }),
      );
      final deliverers = await MasterDataService().getDeliverersOnce();
      expect(deliverers.map((d) => '${d.id}:${d.name}').toList(), [
        '10:ก้องภพ',
        '20:สมปอง',
      ]);
    });

    test('LocalDbService v9 caches customerId, split COD queue, and revives failed syncs', () async {
      final tempDir = await Directory.systemTemp.createTemp('slink_sim_');
      try {
        await sqflite.databaseFactory.setDatabasesPath(tempDir.path);
        final dbService = LocalDbService();
        final db = await dbService.database;
        const ownerUid = '9';

        await dbService.upsertJob({
          'orderId': 701,
          'firebaseJobId': 'fb_701',
          'status': 'pending',
          'jobType': 'delivery',
          'totalAmount': '1000.00',
          'customer': {
            'id': '42',
            'name': 'ลูกค้าทดสอบ',
            'phone': '0899998888',
            'address': 'ท่าข้าม',
            'lat': '16.1',
            'lng': '100.8',
          },
          'items': const [],
        }, ownerUid: ownerUid);
        final active = await dbService.getActiveJobs(ownerUid);
        expect(active.single['customerId'], '42');

        await dbService.queueCompletedJob({
          'jobId': 'fb_701',
          'orderId': 701,
          'customerId': '42',
          'customerName': 'ลูกค้าทดสอบ',
          'collectedCod': 1000.0,
          'codPaymentMethod': 'MIXED',
          'transferAmount': 400.0,
          'signerName': 'ลูกค้าทดสอบ',
        }, ownerUid);
        final pending = await dbService.getPendingSyncItems(ownerUid);
        expect(pending.single['codPaymentMethod'], 'MIXED');
        expect(pending.single['transferAmount'], 400.0);
        expect(pending.single['signerName'], 'ลูกค้าทดสอบ');
        expect(
          await dbService.getCompletedOrQueuedOrderIds(ownerUid),
          contains(701),
        );

        final queueId = pending.single['id'] as int;
        await dbService.updateSyncStatus(queueId, 'failed');
        await dbService.recoverInterruptedSyncs(ownerUid);

        final afterRecover = await dbService.getPendingSyncItems(ownerUid);
        expect(afterRecover, hasLength(1));

        await db.close();
      } finally {
        final dbFile = File(p.join(tempDir.path, 'slink_offline.db'));
        if (await dbFile.exists()) await dbFile.delete();
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      }
    });
  });
}
