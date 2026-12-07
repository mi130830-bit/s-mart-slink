// ไฟล์: lib/features/jobs/providers/job_provider.dart
// [Milestone 2] ปรับให้อ่านงาน active จาก LocalJobRepository (SQLite) แทน Firebase

import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart' as firestore;
import 'package:firebase_storage/firebase_storage.dart' as firebase_storage;

import 'package:s_link/core/services/sync_service.dart';
import 'package:s_link/features/jobs/repositories/local_job_repository.dart';
import 'package:s_link/features/jobs/services/job_service.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

import 'package:s_link/core/services/notification_service.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/auth/models/user.dart';

part 'job_provider_actions_part.dart';

class JobProvider with ChangeNotifier {
  final JobService _jobService;
  final _localRepo = LocalJobRepository();

  // [M2] Active jobs ตอนนี้มาจาก Local SQLite
  List<Job> _activeLocalJobs = [];

  // Firebase Stream สำหรับงาน pending (ยังคงไว้เพื่อรับ notification)
  StreamSubscription? _pendingJobsSubscription;
  StreamSubscription? _driverAssignedJobsSubscription;
  StreamSubscription? _legacyJobsSubscription;

  List<Job> _pendingJobs = [];
  List<Job> _completedJobs = [];
  List<Job> _statsJobs = [];
  List<Job> _driverAssignedJobs = [];
  List<Job> _legacyAssignedJobs = [];
  List<Job> _localAssignedJobs = [];
  Set<String> _locallyCompletedJobIds = {};
  Set<int> _locallyCompletedOrderIds = {};
  Map<String, dynamic> _summaryStats = {};
  bool _isLoading = false;
  bool _isSyncingDown = false;
  String? _pendingJobsError;
  UserModel? _currentUser;

  bool _isLocallyCompleted(Job j) =>
      j.status == 'completed' ||
      _locallyCompletedJobIds.contains(j.id) ||
      (j.localOrderId != null && _locallyCompletedOrderIds.contains(j.localOrderId));

  List<Job> get pendingJobs =>
      _pendingJobs.where((j) => !_isLocallyCompleted(j)).toList();
  List<Job> get completedJobs => _completedJobs;
  List<Job> get statsJobs => _statsJobs;
  List<Job> get activeLocalJobs => _activeLocalJobs;
  String? get pendingJobsError => _pendingJobsError;
  Map<String, dynamic> get summaryStats => _summaryStats;
  bool get isSyncingDown => _isSyncingDown;

  /// รายการลูกค้ารับเองที่ร้าน & Walk-in ภายใน 60 นาที (ให้คนขับเห็นรายการสินค้าทันทีโดยไม่ต้องปล่อยรถ)
  List<Job> get activeYardPickupJobs {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 60));
    final Map<String, Job> map = {};
    for (final j in _activeLocalJobs) {
      if (j.isYardPickup && !_isLocallyCompleted(j) && j.createdAt.isAfter(cutoff)) {
        map[j.id] = j;
      }
    }
    for (final j in _pendingJobs) {
      if (j.isYardPickup && !_isLocallyCompleted(j) && j.createdAt.isAfter(cutoff)) {
        map[j.id] = j;
      }
    }
    final list = map.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  // Merge the local cache with Firestore assignment streams. The cache does
  // not always include assignment/approval fields, so it must never replace
  // the live data used to decide which jobs belong to a driver.
  List<Job> get driverAssignedJobs {
    final Map<String, Job> jobMap = {};

    // Keep locally saved assignments available offline, but only for this
    // driver. Never expose every active cached job to a driver.
    for (final job in _activeLocalJobs) {
      if (_isAssignedToCurrentUser(job)) jobMap[job.id] = job;
    }

    // Firestore is authoritative for assignment and departure approval.
    // These overwrite the cache when both sources contain the same job.
    for (final job in _legacyAssignedJobs) {
      jobMap[job.id] = job;
    }
    for (final job in _driverAssignedJobs) {
      jobMap[job.id] = job;
    }
    for (final job in _pendingJobs) {
      if (_isAssignedToCurrentUser(job)) jobMap[job.id] = job;
    }
    for (final job in _localAssignedJobs) {
      jobMap[job.id] = job;
    }

    final merged = jobMap.values.where((j) => !_isLocallyCompleted(j)).toList();
    merged.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    log('[JobProvider] Serving ${merged.length} assigned jobs');
    return merged;
  }

  bool _isAssignedToCurrentUser(Job job) {
    final ids = _currentAssignmentIds;
    if (ids.isEmpty) return false;
    return (job.driverId != null && ids.contains(job.driverId)) ||
        job.driverIds.any(ids.contains) ||
        job.deliveryTeam.any((member) => ids.contains(member.id));
  }

  Set<String> get _currentAssignmentIds => {
        if (_currentUser?.uid.isNotEmpty == true) _currentUser!.uid,
        if (_currentUser?.employeeId?.isNotEmpty == true)
          _currentUser!.employeeId!,
      };

  bool get isLoading => _isLoading;

  Future<void> _persistAssignedJobsToCache(List<Job> jobs) async {
    final ownerUid = _currentUser?.uid;
    if (ownerUid == null || ownerUid.isEmpty) return;
    for (final job in jobs) {
      if (!_isAssignedToCurrentUser(job) || job.localOrderId == null) continue;
      await _localRepo.updateOfflineAssignment(
        job.localOrderId!,
        job.isDepartureApproved,
        job.driverIds,
        job.vehicleIds ?? const [],
        job.deliveryTeam.map((member) => member.toJson()).toList(),
        ownerUid,
      );
    }
  }

  JobProvider(this._jobService) {
    SyncService().onSyncComplete.listen((_) {
      loadLocalJobs();
    });
  }

  // ═══════════════════════════════════════════════════════
  // [M2] LOAD FROM LOCAL DB
  // ═══════════════════════════════════════════════════════

  /// โหลดงานจาก Local SQLite เพื่อแสดงผลแบบออฟไลน์
  Future<void> loadLocalJobs() async {
    log('[JobProvider] Loading active jobs from Local SQLite...');
    try {
      final ownerUid = _currentUser?.uid;
      if (ownerUid == null || ownerUid.isEmpty) {
        _activeLocalJobs = [];
        return;
      }
      _activeLocalJobs = await _localRepo.getActiveJobs(ownerUid);
      _locallyCompletedJobIds = await _localRepo.getQueuedJobIds(ownerUid);
      _locallyCompletedOrderIds =
          await _localRepo.getCompletedOrQueuedOrderIds(ownerUid);
      log('[JobProvider] Loaded ${_activeLocalJobs.length} jobs from local DB');
      notifyListeners();
    } catch (e) {
      log('[JobProvider] ERROR loading local jobs: $e');
    }
  }

  /// [M2] Sync งานจาก API ลง SQLite แล้ว reload
  Future<void> syncAndRefreshJobs({bool forceFullSync = false}) async {
    if (_isSyncingDown) {
      log('[JobProvider] Already syncing, skipping...');
      return;
    }
    _isSyncingDown = true;
    notifyListeners();

    try {
      log('[JobProvider][syncDown] Starting download from POS Backend...');
      final count =
          await SyncService().syncJobsDown(forceFullSync: forceFullSync);
      log('[JobProvider][syncDown] Downloaded $count jobs. Refreshing local view...');
      await loadLocalJobs();
    } catch (e) {
      log('[JobProvider][syncDown] ERROR: $e');
    } finally {
      _isSyncingDown = false;
      notifyListeners();
    }
  }

  // ═══════════════════════════════════════════════════════
  // EXISTING FUNCTIONS (ยังคงไว้สำหรับ Admin/Requester views)
  // ═══════════════════════════════════════════════════════

  void stopListening() {
    log('[JobProvider] Stopping all listeners...');
    _pendingJobsSubscription?.cancel();
    _driverAssignedJobsSubscription?.cancel();
    _legacyJobsSubscription?.cancel();

    _pendingJobsSubscription = null;
    _driverAssignedJobsSubscription = null;
    _legacyJobsSubscription = null;

    _pendingJobs = [];
    _completedJobs = [];
    _statsJobs = [];
    _driverAssignedJobs = [];
    _legacyAssignedJobs = [];
    _localAssignedJobs = [];
    _activeLocalJobs = [];
    _locallyCompletedJobIds = {};
    _locallyCompletedOrderIds = {};
    _isLoading = false;
    _pendingJobsError = null;

    notifyListeners();
  }

  Future<void> fetchCompletedJobsByRange(
      DateTime startDate, DateTime endDate) async {
    try {
      _isLoading = true;
      notifyListeners();
      final jobs =
          await _jobService.getCompletedJobsByDateRange(startDate, endDate);
      _completedJobs = jobs;
      log('[JobProvider] Fetched ${_completedJobs.length} completed jobs');
    } catch (e) {
      log('[JobProvider] Error fetching completed jobs: $e');
      _completedJobs = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchSummaryStats() async {
    try {
      _isLoading = true;
      notifyListeners();
      final response = await PosApiService().getJobSummaryStats();
      if (response != null && response['success'] == true) {
        _summaryStats = response;
        log('[JobProvider] Summary Stats Loaded: ${response['totalJobs']} jobs');
      }
    } catch (e) {
      log('[JobProvider] fetchSummaryStats Error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchJobStats({int limit = 100}) async {
    try {
      _isLoading = true;
      notifyListeners();
      final now = DateTime.now();
      final sixtyDaysAgo = now.subtract(const Duration(days: 60));
      final history = await PosApiService()
          .getDeliveryHistory(startDate: sixtyDaysAgo, endDate: now);
      _statsJobs = history.map((m) => Job.fromHistory(m)).toList();
      log('[JobProvider] Fetched ${_statsJobs.length} jobs from MySQL history');
    } catch (e) {
      log('[JobProvider] Error fetching stats: $e');
      _statsJobs = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshStreams() async {
    log('[JobProvider] Manual Refresh Requested');
    stopListening();
    if (_currentUser != null) startListeningToJobs(_currentUser);
    notifyListeners();
  }

  void startListeningToJobs(UserModel? currentUser) {
    if (currentUser == null) return;
    _currentUser = currentUser;
    SyncService().setActiveUser(currentUser.uid);

    // [M2] เริ่ม monitor connectivity สำหรับ auto-sync
    SyncService().startMonitoring();

    stopListening();
    _isLoading = true;
    notifyListeners();

    final role = currentUser.role.name.toLowerCase();
    NotificationService.initialize();

    // [M2] โหลดงานจาก Local DB ทันที (ออฟไลน์ได้เลย)
    _localRepo
        .claimUnownedRecords(currentUser.uid)
        .then((_) => loadLocalJobs())
        .then((_) {
      // จากนั้น sync จาก API เพื่ออัปเดต (ถ้ามีเน็ต)
      syncAndRefreshJobs();
    });

    // Firebase Stream ยังคงไว้เพื่อรับ Push Notification งานใหม่
    _pendingJobsSubscription =
        _jobService.getJobsByStatus('pending').listen((jobs) {
      // Check for new jobs → แจ้งเตือน + trigger syncDown
      if (_pendingJobs.isNotEmpty && jobs.length > _pendingJobs.length) {
        final existingIds = _pendingJobs.map((j) => j.id).toSet();
        final addedJobs = jobs.where((j) => !existingIds.contains(j.id)).toList();

        final newDeliveryJobs =
            addedJobs.where((j) => !j.isYardPickup).toList();
        final newPickupJobs =
            addedJobs.where((j) => j.isYardPickup).toList();

        if (role == 'driver') {
          if (newDeliveryJobs.isNotEmpty) {
            NotificationService.showLocalNotification(
              title: '🚚 มีงานจัดส่งใหม่!',
              body: 'มีงานจัดส่งใหม่เข้ามา ${newDeliveryJobs.length} งาน',
            );
          }
          if (newPickupJobs.isNotEmpty) {
            NotificationService.showLocalNotification(
              title: '📦 มีลูกค้ากำลังเข้าไปรับของ!',
              body:
                  'มีรายการลูกค้าเข้ารับของหลังบ้าน ${newPickupJobs.length} รายการ (แตะดูรายการสินค้า)',
            );
          }
        } else {
          // 📦 สำหรับ Admin / Requester / หน้าร้าน: แยกแยะประเภทงานชัดเจน
          if (newDeliveryJobs.isNotEmpty && newPickupJobs.isNotEmpty) {
            NotificationService.showLocalNotification(
              title: '🔔 มีรายการงานใหม่!',
              body:
                  'งานส่งของ ${newDeliveryJobs.length} งาน | รับเอง ${newPickupJobs.length} รายการ',
            );
          } else if (newDeliveryJobs.isNotEmpty) {
            NotificationService.showLocalNotification(
              title: '🚚 มีงานจัดส่งใหม่!',
              body: 'มีงานจัดส่งใหม่เข้ามา ${newDeliveryJobs.length} งาน',
            );
          } else if (newPickupJobs.isNotEmpty) {
            NotificationService.showLocalNotification(
              title: '📦 ลูกค้ารับของเองที่ร้าน',
              body:
                  'มีรายการลูกค้ารับของเองเข้ามาใหม่ ${newPickupJobs.length} รายการ',
            );
          }
        }

        // [M2] Trigger sync เพื่อดึงข้อมูลบิลล่าสุดมาเก็บในมือถือ
        if (addedJobs.isNotEmpty) {
          log('[JobProvider] New job detected in Firebase, triggering syncDown...');
          syncAndRefreshJobs();
        }
      }

      _pendingJobs = jobs;
      _pendingJobsError = null;
      _isLoading = false;
      notifyListeners();
    }, onError: (e, stack) {
      log('[JobProvider] CRITICAL Firebase error: $e\n$stack');
      _pendingJobsError = e.toString();
      _isLoading = false;
      notifyListeners();
    });

    if (role == 'admin' || role == 'requester') {
      final today = DateTime.now();
      fetchCompletedJobsByRange(today, today);
    }

    final assignmentIds = _currentAssignmentIds.toList();
    _driverAssignedJobsSubscription =
        _jobService.getDriverAssignedJobs(assignmentIds).listen((jobs) {
      _driverAssignedJobs = jobs;
      _persistAssignedJobsToCache(jobs).catchError(
        (error) =>
            log('[JobProvider] Failed to cache driver assignments: $error'),
      );
      if (_localAssignedJobs.isNotEmpty) {
        final streamIds = jobs.map((e) => e.id).toSet();
        _localAssignedJobs.removeWhere((local) => streamIds.contains(local.id));
      }
      notifyListeners();
    }, onError: (error) {
      log('[JobProvider] Firebase Driver stream error: $error');
    });

    _legacyJobsSubscription =
        _jobService.getLegacyDriverAssignedJobs(assignmentIds).listen((jobs) {
      _legacyAssignedJobs = jobs;
      _persistAssignedJobsToCache(jobs).catchError(
        (error) =>
            log('[JobProvider] Failed to cache legacy assignments: $error'),
      );
      notifyListeners();
    }, onError: (error) {
      log('[JobProvider] Firebase Legacy stream error: $error');
    });
  }

  // ═══════════════════════════════════════════════════════
  // JOB ACTIONS
  // ═══════════════════════════════════════════════════════

  Future<void> createNewJob(Job job) async {
    try {
      await _jobService.createJob(job);
    } catch (e) {
      log('[JobProvider] Error creating job: $e');
      rethrow;
    }
  }

  Future<void> claimJob(String jobId, String driverUid) async {
    try {
      await _jobService.claimJob(jobId, driverUid);
    } catch (e) {
      log('[JobProvider] Error claiming job: $e');
      rethrow;
    }
  }

  Future<void> completeJob(
      String jobId,
      String driverUid,
      String proofImage,
      firestore.GeoPoint proofLocation,
      List<Map<String, dynamic>> deliveryTeamData,
      {double? collectedCod,
      String codPaymentMethod = 'CASH',
      double? transferAmount,
      String? customerId,
      int? orderId,
      String? slipImage,
      String? customerSignatureBase64,
      String? signerName,
      bool forceOffline = false,
      String? localProofFallback,
      String? localSlipFallback}) async {
    try {
      final connectivityResult = await Connectivity().checkConnectivity();
      bool isOffline =
          forceOffline || connectivityResult.contains(ConnectivityResult.none);

      Map<String, dynamic> buildOfflinePayload({
        required String effectiveProof,
        required String? effectiveSlip,
      }) => {
            'jobId': jobId,
            'driverUid': driverUid,
            'localImagePath': effectiveProof,
            'lat': proofLocation.latitude,
            'lng': proofLocation.longitude,
            'timestamp': DateTime.now().toIso8601String(),
            'deliveryTeam': deliveryTeamData,
            if (collectedCod != null) 'collectedCod': collectedCod,
            'codPaymentMethod': codPaymentMethod,
            if (transferAmount != null) 'transferAmount': transferAmount,
            if (customerId != null) 'customerId': customerId,
            if (orderId != null) 'orderId': orderId,
            if (effectiveSlip != null && effectiveSlip.isNotEmpty)
              'slipImage': effectiveSlip,
            if (customerSignatureBase64 != null &&
                customerSignatureBase64.isNotEmpty)
              'customerSignatureBase64': customerSignatureBase64,
            if (signerName != null && signerName.trim().isNotEmpty)
              'signerName': signerName.trim(),
          };

      void markCompletedInMemory() {
        _locallyCompletedJobIds.add(jobId);
        if (orderId != null) _locallyCompletedOrderIds.add(orderId);
        _activeLocalJobs.removeWhere(
            (j) => j.id == jobId || (orderId != null && j.localOrderId == orderId));
        _pendingJobs.removeWhere(
            (j) => j.id == jobId || (orderId != null && j.localOrderId == orderId));
        _localAssignedJobs.removeWhere(
            (j) => j.id == jobId || (orderId != null && j.localOrderId == orderId));
        _legacyAssignedJobs.removeWhere(
            (j) => j.id == jobId || (orderId != null && j.localOrderId == orderId));
        final index = _driverAssignedJobs.indexWhere((j) => j.id == jobId);
        if (index != -1) {
          _driverAssignedJobs[index] = _driverAssignedJobs[index].copyWith(
            status: 'completed',
            proofImage: proofImage,
            proofLocation: proofLocation,
            completedAt: DateTime.now(),
          );
        }
        notifyListeners();
      }

      if (isOffline) {
        log('[JobProvider] OFFLINE: Saving job locally first...');
        final effectiveProof = proofImage.isNotEmpty
            ? proofImage
            : (localProofFallback ?? '');
        final effectiveSlip = (slipImage != null && slipImage.isNotEmpty)
            ? slipImage
            : localSlipFallback;

        if (orderId != null) {
          await _localRepo.markCompleted(
            orderId: orderId,
            ownerUid: driverUid,
            proofImagePath: effectiveProof,
            proofLat: proofLocation.latitude,
            proofLng: proofLocation.longitude,
          );
        }

        await SyncService().saveOfflineJob(
          buildOfflinePayload(
            effectiveProof: effectiveProof,
            effectiveSlip: effectiveSlip,
          ),
          ownerUid: driverUid,
        );

        markCompletedInMemory();
        log('[JobProvider] Offline job saved. Will sync when online.');
        return;
      }

      // ── Online: COD Payment (fail-safe: queue & throw on real failure) ─
      if (collectedCod != null && collectedCod > 0) {
        final codRes = await PosApiService().payCodDebtDetailed(
          jobId: jobId,
          customerId: customerId ?? '',
          amount: collectedCod,
          driverId: driverUid,
          orderId: orderId,
          paymentMethod: codPaymentMethod,
          transferAmount: transferAmount,
        );
        if (!codRes.success && !codRes.alreadySettled) {
          log('[JobProvider] COD failed for Job $jobId: ${codRes.error}');
          final effectiveProof = proofImage.isNotEmpty
              ? proofImage
              : (localProofFallback ?? '');
          final effectiveSlip = (slipImage != null && slipImage.isNotEmpty)
              ? slipImage
              : localSlipFallback;
          await SyncService().saveOfflineJob(
            buildOfflinePayload(
              effectiveProof: effectiveProof,
              effectiveSlip: effectiveSlip,
            ),
            ownerUid: driverUid,
          );
          markCompletedInMemory();
          throw StateError(
              'บันทึกยอดเก็บเงินปลายทางไม่สำเร็จ ระบบได้สำรองข้อมูลเข้าคิวซิงค์อัตโนมัติแล้ว: ${codRes.error ?? ""}');
        }
      }

      // ── [M2] บันทึกลง Local SQLite ก่อน (Local-first) ─────────────
      if (orderId != null) {
        await _localRepo.markCompleted(
          orderId: orderId,
          ownerUid: driverUid,
          proofImagePath: proofImage,
          proofLat: proofLocation.latitude,
          proofLng: proofLocation.longitude,
        );
        log('[JobProvider] Job orderId=$orderId marked completed in local DB');
      }

      // ── ส่ง API บันทึก delivery_history (ถ้าล้มเหลวให้เข้าคิวซิงค์อัตโนมัติ) ─
      try {
        await _notifyPosBackend(
          jobId: jobId,
          orderId: orderId,
          deliveryTeamData: deliveryTeamData,
          proofLocation: proofLocation,
          collectedCod: collectedCod,
          proofImage: proofImage,
          slipImage: slipImage,
          customerSignatureBase64: customerSignatureBase64,
          signerName: signerName,
        );
      } catch (e) {
        log('[JobProvider] _notifyPosBackend failed; queueing offline: $e');
        final effectiveProof = proofImage.isNotEmpty
            ? proofImage
            : (localProofFallback ?? '');
        final effectiveSlip = (slipImage != null && slipImage.isNotEmpty)
            ? slipImage
            : localSlipFallback;
        await SyncService().saveOfflineJob(
          buildOfflinePayload(
            effectiveProof: effectiveProof,
            effectiveSlip: effectiveSlip,
          ),
          ownerUid: driverUid,
        );
        markCompletedInMemory();
        return;
      }

      // ── Update Firebase Signal (non-fatal & skip local_ SQLite-only jobs) ─
      if (jobId.isNotEmpty && !jobId.startsWith('local_')) {
        try {
          await _jobService.completeJob(jobId,
              driverUid: driverUid,
              proofImage: proofImage,
              proofLocation: proofLocation,
              deliveryTeamData: deliveryTeamData,
              collectedCod: collectedCod);
        } catch (e) {
          log('[JobProvider] Firebase completeJob signal skipped/failed (non-fatal): $e');
        }
      }

      // ── [M2] ลบงานออกจาก Local SQLite หลัง sync สำเร็จ ───────────
      if (orderId != null) {
        await _localRepo.deleteJob(orderId, driverUid);
      }
      markCompletedInMemory();
      log('[JobProvider] Job orderId=$orderId cleaned up after successful sync');

      // ── GPS Status Update ────────────────────────────────────────────
      try {
        final vehicleEntries = deliveryTeamData
            .where((e) => e['type'] == 'car' || e['type'] == 'vehicle')
            .toList();
        for (final vehicleEntry in vehicleEntries) {
          final String vehicleNameForGps =
              (vehicleEntry['name']?.toString().trim().isNotEmpty == true
                      ? vehicleEntry['name']
                      : vehicleEntry['licensePlate'])
                  ?.toString() ??
              'ไม่ระบุรถ';

          await PosApiService().postRaw('/gps/update_job', {
            'vehicle': vehicleNameForGps,
            'jobStatus': 'กำลังกลับร้าน',
          }).timeout(const Duration(seconds: 3));
        }
      } catch (e) {
        log('[JobProvider] GPS status update failed (non-fatal): $e');
      }
    } catch (e) {
      log('[JobProvider] Error completing job: $e');
      rethrow;
    }
  }

  void _notifyListeners() => notifyListeners();

  @override
  void dispose() {
    stopListening();
    super.dispose();
  }
}
