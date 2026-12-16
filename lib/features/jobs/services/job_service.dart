import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

/// SQL-First JobService: ใช้ POS Backend API (/api/v1/jobs/*) เป็นแหล่งข้อมูลหลัก
class JobService {
  final PosApiService _api = PosApiService();
  final StreamController<List<Job>> _activeJobsController =
      StreamController<List<Job>>.broadcast();
  List<Job> _latestActiveJobs = [];
  Timer? _pollTimer;
  bool _isFetching = false;

  void _ensurePolling() {
    if (_pollTimer != null) return;
    unawaited(refreshActiveJobs());
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      unawaited(refreshActiveJobs());
    });
  }

  Future<void> refreshActiveJobs() async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      final rawList = await _api.getActiveJobs();
      _latestActiveJobs = rawList.map((e) => Job.fromApi(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (!_activeJobsController.isClosed) {
        _activeJobsController.add(_latestActiveJobs);
      }
    } catch (e) {
      debugPrint('⚠️ [JobService] refreshActiveJobs error: $e');
      if (!_activeJobsController.isClosed && _latestActiveJobs.isNotEmpty) {
        _activeJobsController.add(_latestActiveJobs);
      }
    } finally {
      _isFetching = false;
    }
  }

  Stream<List<Job>> _activeJobsStream() {
    _ensurePolling();
    return Stream<List<Job>>.multi((controller) {
      if (_latestActiveJobs.isNotEmpty) {
        controller.add(_latestActiveJobs);
      }
      final sub = _activeJobsController.stream.listen(
        controller.add,
        onError: controller.addError,
      );
      controller.onCancel = sub.cancel;
    });
  }

  // 1. Get Jobs by Status Stream (SQL Polling Broadcast)
  Stream<List<Job>> getJobsByStatus(String status, {String? jobType}) {
    final targetStatus = status.toLowerCase();
    return _activeJobsStream().map((jobs) {
      return jobs.where((j) {
        final s = j.status.toLowerCase();
        if (targetStatus == 'pending') {
          if (s != 'pending' &&
              s != 'accepted' &&
              s != 'preparing') {
            return false;
          }
        } else if (s != targetStatus) {
          return false;
        }
        if (jobType != null && jobType.isNotEmpty && j.jobType != jobType) {
          return false;
        }
        return true;
      }).toList();
    });
  }

  // 2. Get Assigned Jobs for a Driver (Multi-Driver Support via driver_ids or team)
  Stream<List<Job>> getDriverAssignedJobs(List<String> assignmentIds) {
    final idSet = assignmentIds.where((e) => e.trim().isNotEmpty).toSet();
    if (idSet.isEmpty) return Stream.value([]);
    return _activeJobsStream().map((jobs) {
      return jobs.where((j) {
        if (j.status == 'completed' || j.status == 'cancelled') return false;
        return (j.driverId != null && idSet.contains(j.driverId)) ||
            j.driverIds.any(idSet.contains) ||
            j.deliveryTeam.any((m) => idSet.contains(m.id));
      }).toList();
    });
  }

  // 2b. Legacy support (included in getDriverAssignedJobs above)
  Stream<List<Job>> getLegacyDriverAssignedJobs(List<String> assignmentIds) {
    return Stream.value([]);
  }

  // 2c. Stream specifically for "Pickup" jobs
  Stream<List<Job>> getPickupJobs() {
    return _activeJobsStream().map((jobs) {
      return jobs
          .where((j) =>
              j.status == 'pending' &&
              (j.jobType == 'pickup' || j.jobType == 'customer_pickup'))
          .toList();
    });
  }

  // 3. Get Completed Jobs from MySQL /api/v1/jobs/history
  Future<List<Job>> getCompletedJobsByDateRange(
      DateTime start, DateTime end) async {
    final rows = await _api.getDeliveryHistory(
      startDate: start,
      endDate: end,
    );
    return rows.map((row) => Job.fromHistory(row)).toList()
      ..sort((a, b) => (b.completedAt ?? b.createdAt)
          .compareTo(a.completedAt ?? a.createdAt));
  }

  Future<List<Job>> getAllCompletedJobsForReport() async {
    final now = DateTime.now();
    return getCompletedJobsByDateRange(
      DateTime(now.year, now.month, 1),
      now,
    );
  }

  // 4. Get Jobs by Status and Creator (for Requesters)
  Stream<List<Job>> getJobsByStatusAndCreator(String status, String creatorUid) {
    final target = status.toLowerCase();
    return _activeJobsStream().map((jobs) {
      return jobs
          .where((j) => j.status.toLowerCase() == target && j.createdBy == creatorUid)
          .toList();
    });
  }

  // 5. Create New Job in MySQL
  Future<void> createJob(Job newJob) async {
    await _api.createJobViaApi({
      if (newJob.localOrderId != null) 'orderId': newJob.localOrderId,
      'jobType': newJob.jobType,
      'note': newJob.details ?? '',
      'createdBy': newJob.createdBy,
      'palletOutQty': newJob.palletOutQty,
      'palletType': newJob.palletType,
      'billImageUrls': newJob.billImageUrls,
      'totalAmount': newJob.price ?? 0.0,
      'paymentMethod': newJob.paymentMethod ?? 'credit',
      'customer': {
        'name': newJob.customer.name,
        'phone': newJob.customer.phoneNumber,
        'address': newJob.customer.address,
        if (newJob.destinationLocation != null)
          'lat': newJob.destinationLocation!.latitude.toString(),
        if (newJob.destinationLocation != null)
          'lng': newJob.destinationLocation!.longitude.toString(),
      },
      'items': newJob.items.map((e) => e.toJson()).toList(),
    });
    await refreshActiveJobs();
  }

  // 6. Claim Job
  Future<void> claimJob(String jobId, String driverUid) async {
    await _api.claimJobApi(jobId, driverUid);
    await refreshActiveJobs();
  }

  // 7. Complete Job (Backend /jobs/complete handles MySQL archival & completion)
  Future<void> completeJob(
    String jobId, {
    required String driverUid,
    required String proofImage,
    required dynamic proofLocation,
    required List<Map<String, dynamic>> deliveryTeamData,
    double? collectedCod,
  }) async {
    await refreshActiveJobs();
  }

  // 7b. Complete Pickup Job (No Photo Required)
  Future<void> completePickupJob(String jobId, String staffUid) async {
    await _api.updateJobApi(jobId, {
      'status': 'COMPLETED',
      'driverIds': [staffUid],
    });
    await refreshActiveJobs();
  }

  Future<void> updateJob(String jobId, Map<String, dynamic> updates) async {
    await _api.updateJobApi(jobId, updates);
    await refreshActiveJobs();
  }

  Future<void> approveJobDeparture(
      String jobId, Map<String, dynamic> payload) async {
    await _api.approveJobDepartureApi(jobId, payload);
    await refreshActiveJobs();
  }

  // 8. Delete / Cancel Job
  Future<void> deleteJob(String jobId) async {
    await _api.deleteJobApi(jobId);
    await refreshActiveJobs();
  }

  // 9. Update Job Status
  Future<void> updateJobStatus(String jobId, String status) async {
    await _api.updateJobApi(jobId, {'status': status.toUpperCase()});
    await refreshActiveJobs();
  }

  // 10. Delete All Completed Jobs (preserved in SQL delivery_history)
  Future<int> deleteAllCompletedJobs() async => 0;

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }
}
