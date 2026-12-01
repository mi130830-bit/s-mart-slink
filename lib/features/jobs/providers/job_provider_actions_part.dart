part of 'job_provider.dart';

extension JobProviderActionsExt on JobProvider {
  Future<void> _notifyPosBackend({
    required String jobId,
    int? orderId,
    required List<Map<String, dynamic>> deliveryTeamData,
    required firestore.GeoPoint proofLocation,
    double? collectedCod,
    String? proofImage,
    String? slipImage,
    String? customerSignatureBase64,
    String? signerName,
  }) async {
    final tag = '[JobProvider][_notifyPosBackend]';
    try {
      log('$tag Fetching job data from Firestore for jobId=$jobId...');
      final doc = await firestore.FirebaseFirestore.instance
          .collection('jobs')
          .doc(jobId)
          .get();
      if (!doc.exists) {
        log('$tag Firestore doc not found, building payload from local data...');
      }
      final data = doc.data() ?? {};

      final customer = data['customer'] as Map<String, dynamic>? ?? {};
      final double totalAmount =
          (data['price'] as num?)?.toDouble() ?? collectedCod ?? 0.0;

      List<String> drivers = [];
      String vehiclePlate = '';
      for (var m in deliveryTeamData) {
        final isVehicle = m['type'] == 'car' || m['type'] == 'vehicle';
        if (!isVehicle) {
          final name = m['name']?.toString() ?? '';
          if (name.isNotEmpty) drivers.add(name);
        } else if (vehiclePlate.isEmpty) {
          vehiclePlate =
              m['vehicle_plate']?.toString() ?? m['name']?.toString() ?? '';
        }
      }

      final body = jsonEncode({
        'orderId': orderId ?? data['localOrderId'] ?? data['order_id'] ?? 0,
        'firebaseJobId': jobId,
        'driverName': drivers.join(', '),
        'vehiclePlate': vehiclePlate,
        'customerName': customer['name'] ?? '',
        'customerPhone': customer['phoneNumber'] ?? customer['phone'] ?? '',
        'customerAddress': customer['address'] ?? '',
        'totalAmount': totalAmount,
        'jobType': data['job_type'] ?? 'delivery',
        'note': data['details'] ?? '',
        'latitude': proofLocation.latitude,
        'longitude': proofLocation.longitude,
        'billImageUrl': proofImage ?? data['proof_image'] ?? '',
        'slipImageUrl': slipImage ?? '',
        'collectedCod': collectedCod,
        if (customerSignatureBase64 != null &&
            customerSignatureBase64.isNotEmpty)
          'customerSignatureBase64': customerSignatureBase64,
        if (signerName != null && signerName.trim().isNotEmpty)
          'signerName': signerName.trim(),
      });

      final result = await PosApiService().postRaw('/jobs/complete', body);
      log('$tag POS Backend recorded: $result');
    } catch (e) {
      log('$tag Error: $e');
      rethrow;
    }
  }

  Future<void> completePickupJob(String jobId, String staffUid) async {
    try {
      await _jobService.completePickupJob(jobId, staffUid);
    } catch (e) {
      log('[JobProvider] Error completing pickup job: $e');
      rethrow;
    }
  }

  Future<void> deleteJob(String jobId) async {
    Job? cachedJob;
    for (final job in _activeLocalJobs) {
      if (job.id == jobId) {
        cachedJob = job;
        break;
      }
    }
    if (cachedJob != null) {
      await removeCachedJob(cachedJob);
    }

    await _jobService.deleteJob(jobId);
    _notifyListeners();
  }

  /// Remove a stale job from the offline cache. This is used when Firestore
  /// confirms that the job document no longer exists.
  Future<void> removeCachedJob(Job job) async {
    final orderId = job.localOrderId;
    if (orderId != null) {
      final ownerUid = _currentUser?.uid;
      if (ownerUid != null && ownerUid.isNotEmpty) {
        await _localRepo.deleteJob(orderId, ownerUid);
      }
      _activeLocalJobs.removeWhere(
          (cached) => cached.localOrderId == orderId || cached.id == job.id);
    } else {
      _activeLocalJobs.removeWhere((cached) => cached.id == job.id);
    }
    _notifyListeners();
  }

  Future<void> updateJob(String jobId, Map<String, dynamic> updates) async {
    try {
      await firestore.FirebaseFirestore.instance
          .collection('jobs')
          .doc(jobId)
          .update(updates);
      _notifyListeners();
    } catch (e) {
      log('[JobProvider] Error updating job: $e');
      rethrow;
    }
  }

  Future<List<String>> uploadJobImages(List<File> images) async {
    List<String> newUrls = [];
    for (var file in images) {
      final String fileName =
          'bills/${DateTime.now().millisecondsSinceEpoch}_${newUrls.length}.jpg';
      final ref =
          firebase_storage.FirebaseStorage.instance.ref().child(fileName);
      await ref.putFile(file);
      newUrls.add(await ref.getDownloadURL());
    }
    return newUrls;
  }

  Future<void> approveJobDeparture(String jobId,
      {String? driverId,
      List<String>? driverIds,
      List<String>? vehicleIds,
      List<DeliveryTeamItem>? deliveryTeam}) async {
    try {
      final Map<String, dynamic> updates = {'is_departure_approved': true};

      if (driverIds != null && driverIds.isNotEmpty) {
        updates['driver_ids'] = driverIds;
        updates['driver_id'] = driverIds.first;
      } else if (driverId != null && driverId.isNotEmpty) {
        updates['driver_id'] = driverId;
        updates['driver_ids'] = [driverId];
      }

      if (vehicleIds != null && vehicleIds.isNotEmpty) {
        updates['vehicle_ids'] = vehicleIds;
      }

      if (deliveryTeam != null && deliveryTeam.isNotEmpty) {
        updates['delivery_team'] = deliveryTeam.map((e) => e.toJson()).toList();
      }

      Job? jobToUpdate;
      var sourceList = _pendingJobs;
      var index = sourceList.indexWhere((j) => j.id == jobId);

      if (index == -1) {
        sourceList = _driverAssignedJobs;
        index = sourceList.indexWhere((j) => j.id == jobId);
      }

      if (index != -1) {
        jobToUpdate = sourceList[index];
        final List<String> newDriverIds = driverIds ??
            (driverId != null ? [driverId] : jobToUpdate.driverIds);
        final String? newDriverId =
            newDriverIds.isNotEmpty ? newDriverIds.first : jobToUpdate.driverId;

        final updatedJob = jobToUpdate.copyWith(
          isDepartureApproved: true,
          driverIds: newDriverIds,
          driverId: newDriverId,
          vehicleIds: vehicleIds ?? jobToUpdate.vehicleIds,
          deliveryTeam: deliveryTeam ?? jobToUpdate.deliveryTeam,
        );

        sourceList[index] = updatedJob;

        // Save to Local SQLite
        if (updatedJob.localOrderId != null) {
          await _localRepo.updateOfflineAssignment(
            updatedJob.localOrderId!,
            true,
            updatedJob.driverIds,
            updatedJob.vehicleIds ?? [],
            updatedJob.deliveryTeam.map((e) => e.toJson()).toList(),
            _currentUser?.uid ?? '',
          );
        }

        final assignedIndex =
            _driverAssignedJobs.indexWhere((j) => j.id == jobId);
        if (assignedIndex != -1) {
          _driverAssignedJobs[assignedIndex] = updatedJob;
        } else {
          if (newDriverIds.any(_currentAssignmentIds.contains)) {
            _driverAssignedJobs.add(updatedJob);
            _localAssignedJobs.add(updatedJob);
            _driverAssignedJobs
                .sort((a, b) => b.createdAt.compareTo(a.createdAt));
          }
        }

        _notifyListeners();
      }

      await firestore.FirebaseFirestore.instance
          .collection('jobs')
          .doc(jobId)
          .update(updates);

      // GPS Status Update
      try {
        final jobCustomerName = jobToUpdate?.customer.name ?? 'ไม่ระบุชื่อ';
        String teamNames = '';
        final effectiveTeam = deliveryTeam ?? jobToUpdate?.deliveryTeam ?? [];
        if (effectiveTeam.isNotEmpty) {
          final people = effectiveTeam
              .where((e) => e.type != 'vehicle')
              .map((e) => e.name)
              .toList();
          if (people.isNotEmpty) teamNames = ' (${people.join(', ')})';
        }

        final vehicleItemsDep = effectiveTeam
            .where((e) => e.type == 'car' || e.type == 'vehicle')
            .toList();

        final double? jobPrice = jobToUpdate?.price;
        final String paymentMethod =
            jobToUpdate?.paymentMethod?.trim().toLowerCase() ?? '';
        final bool isCod = jobToUpdate?.isCod ?? false;

        for (final vehicleItemDep in vehicleItemsDep) {
          final String vehicleNameDep = vehicleItemDep.name.trim().isNotEmpty
              ? vehicleItemDep.name
              : vehicleItemDep.licensePlate ?? 'ไม่ระบุรถ';

          await PosApiService().postRaw('/gps/update_job', {
            'vehicle': vehicleNameDep,
            'jobStatus': 'กำลังส่งของ: $jobCustomerName$teamNames',
            'orderId': jobToUpdate?.localOrderId ?? 0,
            'customerName': jobCustomerName,
            'customerPhone': jobToUpdate?.customer.phoneNumber ?? '',
            'customerAddress': jobToUpdate?.customer.address ?? '',
            'destinationLat': jobToUpdate?.destinationLocation?.latitude,
            'destinationLng': jobToUpdate?.destinationLocation?.longitude,
            'price': jobPrice ?? 0.0,
            'isCod': isCod,
            'paymentMethod': paymentMethod,
            'driverNames': teamNames.replaceAll(RegExp(r'[\(\)]'), '').trim(),
          }).timeout(const Duration(seconds: 3));
        }
      } catch (e) {
        log('[JobProvider] GPS status update failed (non-fatal): $e');
      }
    } catch (e) {
      log('[JobProvider] Error approving departure: $e');
      rethrow;
    }
  }

  Future<int> deleteExportedCompletedJobs() async {
    try {
      final deletedCount = await _jobService.deleteAllCompletedJobs();
      if (deletedCount > 0) _notifyListeners();
      return deletedCount;
    } catch (e) {
      log('[JobProvider] Error deleting all completed jobs: $e');
      rethrow;
    }
  }

}
