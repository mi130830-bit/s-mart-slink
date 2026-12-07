import 'package:s_link/utils/snackbar_utils.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';

import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';

import 'package:s_link/features/master_data/providers/master_data_provider.dart';
import 'package:s_link/features/common/screens/full_screen_image.dart';
import 'package:s_link/features/auth/services/user_service.dart';
import 'package:s_link/features/auth/models/user.dart';

import 'complete_job_form.dart';
import 'widgets/job_detail/edit_job_dialog.dart';
import 'widgets/job_detail/approve_departure_dialog.dart';
import 'widgets/job_detail/job_status_card.dart';
import 'widgets/job_detail/job_detail_items.dart';

class JobDetailScreen extends StatefulWidget {
  final Job job;
  const JobDetailScreen({super.key, required this.job});

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  bool _isActionLoading = false;
  List<String> _selectedDriverIds = [];
  List<String> _selectedVehicleIds = [];

  @override
  void initState() {
    super.initState();
    // โหลดข้อมูลคนขับ/รถที่ถูกเลือกไว้แล้ว (ถ้ามี)
    if (widget.job.driverIds.isNotEmpty) {
      _selectedDriverIds = List.from(widget.job.driverIds);
    } else if (widget.job.driverId != null) {
      _selectedDriverIds = [widget.job.driverId!];
    }
    if (widget.job.vehicleIds != null) {
      _selectedVehicleIds = List.from(widget.job.vehicleIds!);
    }
  }

  // --- Logic Functions ---

  Future<void> _confirmDeleteJob() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบงานนี้?'),
        content: const Text('การกระทำนี้ไม่สามารถย้อนกลับได้'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child:
                const Text('ยืนยันลบ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (shouldDelete != true) return;
    if (!mounted) return;

    try {
      await Provider.of<JobProvider>(context, listen: false)
          .deleteJob(widget.job.id);

      if (!mounted) return;

      Navigator.pop(context);
      SnackbarUtils.showLeft(context, 'ลบงานเรียบร้อย');
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    }
  }

  Future<void> _launchGoogleMapsNavigation(double lat, double lng) async {
    final Uri appUrl = Uri.parse('google.navigation:q=$lat,$lng');
    final Uri webUrl = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

    try {
      if (!await launchUrl(appUrl, mode: LaunchMode.externalApplication)) {
        if (!await launchUrl(webUrl, mode: LaunchMode.externalApplication)) {
          throw 'Could not launch maps';
        }
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'ไม่สามารถเปิดแผนที่ได้');
      }
    }
  }

  void _showEditJobDialog(Job job) {
    showEditJobDialog(
        context,
        job,
        (updates, newImages) =>
            _performUpdateJob(context, job.id, updates, newImages));
  }

  Future<void> _performUpdateJob(BuildContext ctx, String jobId,
      Map<String, dynamic> updates, List<File> newImages) async {
    final navigator = Navigator.of(ctx);
    final provider = Provider.of<JobProvider>(ctx, listen: false);
    try {
      if (newImages.isNotEmpty) {
        if (mounted) SnackbarUtils.showLeft(context, 'กำลังอัปโหลดรูปภาพ...');
        final newUrls = await provider.uploadJobImages(newImages);
        final currentImages =
            List<String>.from(updates['bill_image_urls'] ?? []);
        updates['bill_image_urls'] = [...currentImages, ...newUrls];
      }

      await provider.updateJob(jobId, updates);
      if (mounted) {
        navigator.pop();
        SnackbarUtils.showLeft(context, 'อัปเดตข้อมูลเรียบร้อย');
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    }
  }

  void _viewProofLocation(GeoPoint proofLocation) {
    _launchGoogleMapsNavigation(
        proofLocation.latitude, proofLocation.longitude);
  }

  void _openImage(String url) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => FullScreenImage(imageUrl: url)),
    );
  }

  // --- UI Builder ---
  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final currentUser = authProvider.currentUser;
    final masterDataProvider =
        Provider.of<MasterDataProvider>(context, listen: false);

    final bool isHistory = widget.job.id.startsWith('HIST') ||
        widget.job.id.startsWith('history_') ||
        widget.job.id.startsWith('#HIST');
    final bool isLocal = widget.job.id.startsWith('local_');

    String titleText;
    if (isHistory) {
      titleText = 'งาน ${widget.job.id.replaceAll('#', '')}';
    } else if (isLocal) {
      titleText = 'งาน ${widget.job.localOrderId ?? "(ออฟไลน์)"}';
    } else {
      final shortId = widget.job.id.length >= 4
          ? widget.job.id.substring(0, 4).toUpperCase()
          : widget.job.id.toUpperCase();
      titleText = 'งาน #$shortId';
    }

    final appBar = AppBar(
      title: Text(titleText),
      actions: [
        // Delete button for Admin (only on live Firestore jobs)
        if (!isHistory && !isLocal && authProvider.isUserAdmin && !authProvider.isUserDriver)
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: () => _confirmDeleteJob(),
          ),
        // Edit button for Admin or Cashier (only on live Firestore jobs)
        if (!isHistory && !isLocal && (authProvider.isUserAdmin || authProvider.isUserRequester))
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () {
              final jp = Provider.of<JobProvider>(context, listen: false);
              final liveJob = jp.pendingJobs
                      .firstWhereOrNull((j) => j.id == widget.job.id) ??
                  jp.driverAssignedJobs
                      .firstWhereOrNull((j) => j.id == widget.job.id) ??
                  widget.job;
              _showEditJobDialog(liveJob);
            },
          ),
      ],
    );

    if (isHistory || isLocal) {
      return Scaffold(
        appBar: appBar,
        body: _buildJobContent(
            widget.job, currentUser, masterDataProvider, authProvider),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance
            .collection('jobs')
            .doc(widget.job.id)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final jobSnapshot = snapshot.data!;
          if (!jobSnapshot.exists) {
            // A cached job can outlive a Firestore deletion. Remove it now so
            // it cannot keep reappearing in the active-job list.
            if (widget.job.localOrderId != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  Provider.of<JobProvider>(context, listen: false)
                      .removeCachedJob(widget.job);
                }
              });
            }
            if (widget.job.status == 'completed') {
              return _buildJobContent(
                  widget.job, currentUser, masterDataProvider, authProvider);
            }
            return const Center(child: Text('ไม่พบงานนี้แล้ว (อาจถูกลบ)'));
          }

          // Merge Firebase realtime status with SQLite local items/orderId
          final firestoreJob = Job.fromFirestore(jobSnapshot);
          final currentJob = firestoreJob.copyWith(
            items: widget.job.items.isNotEmpty
                ? widget.job.items
                : firestoreJob.items,
            localOrderId: widget.job.localOrderId ?? firestoreJob.localOrderId,
          );

          return _buildJobContent(
              currentJob, currentUser, masterDataProvider, authProvider);
        },
      ),
    );
  }

  Widget _buildJobContent(
      Job currentJob,
      dynamic currentUser,
      MasterDataProvider masterDataProvider,
      AuthenticationProvider authProvider) {
    final hasDriver =
        currentJob.driverId != null && currentJob.driverId!.isNotEmpty;
    final currentUserIds = <String>{
      if (currentUser?.uid?.isNotEmpty == true) currentUser.uid,
      if (currentUser?.employeeId?.isNotEmpty == true) currentUser.employeeId,
    };
    final isMyJob = (currentJob.driverId != null &&
            currentUserIds.contains(currentJob.driverId)) ||
        currentJob.driverIds.any(currentUserIds.contains) ||
        currentJob.deliveryTeam.any((m) => currentUserIds.contains(m.id));
    final isCompleted = currentJob.status == 'completed';
    final isAdmin = authProvider.isUserAdmin;
    final isRequester = authProvider.isUserRequester;
    final isDriver = authProvider.isUserDriver;
    final canApprove = authProvider.canApproveJobDeparture;
    final isPickup = currentJob.isYardPickup;

    String? driverNameDisplay;
    if (isCompleted || hasDriver) {
      final driverInTeam = currentJob.deliveryTeam
          .firstWhereOrNull((d) => d.type == 'driver' || d.type == 'staff');
      if (driverInTeam != null) {
        driverNameDisplay = driverInTeam.name;
      } else {
        final d = masterDataProvider.deliverers
            .firstWhereOrNull((d) => d.id == currentJob.driverId);
        driverNameDisplay = d?.name;
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Status Card
          JobStatusCard(
            job: currentJob,
            driverName: driverNameDisplay,
            canApprove: canApprove,
          ),

          // 🪵 แบนเนอร์เตือนพาเลทที่ไปกับรถ
          if (currentJob.hasPallets) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD97706), width: 1.5),
              ),
              child: Row(
                children: [
                  const Icon(Icons.layers_rounded, color: Color(0xFFD97706), size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '🪵 มีพาเลทไปกับเที่ยวนี้: ${currentJob.palletOutQty} อัน',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB45309),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          '⚠️ คนขับโปรดยกพาเลทกลับร้าน หรือเก็บค่ามัดจำตามที่ระบุ',
                          style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Show Map Button for both active and completed jobs
          _buildMapButton(
              currentJob.customer.address, currentJob.destinationLocation),

          const SizedBox(height: 16),

          // 2. Customer Info
          _buildSectionTitle('ข้อมูลลูกค้า'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person, color: Colors.blue),
              title: Text(currentJob.customer.name,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('โทร: ${currentJob.customer.phoneNumber}'),
                  Text('ที่อยู่: ${currentJob.customer.address}'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 3. รายละเอียดงาน & บิล
          if ((currentJob.details != null && currentJob.details!.isNotEmpty) ||
              currentJob.billImageUrl != null) ...[
            _buildSectionTitle('รายละเอียดงาน'),
            JobDetailItems(job: currentJob, onOpenImage: _openImage),
            const SizedBox(height: 24),
          ],

          // 4. Proof & Team
          if (isCompleted) ...[
            _buildSectionTitle('หลักฐานการส่งงาน (Proof)'),
            _buildProofSection(currentJob),
            const SizedBox(height: 24),
            _buildSectionTitle('ทีมจัดส่ง & รถที่ใช้'),
            _buildDeliveryTeamList(currentJob.deliveryTeam),
            const SizedBox(height: 24),
          ],

          // 5. Action Buttons
          // A driver assigned to this job must be able to submit proof and
          // complete it even when departure approval was missed. Previously
          // the approval check hid this action entirely for drivers.
          if ((isAdmin || isRequester || isMyJob) && !isPickup && !isCompleted)
            _buildCompleteButton(
              currentJob,
              canCompleteWithoutDepartureApproval: isDriver && isMyJob,
            ),

          // 6. Departure approval button (Admin or Cashier — never for pickup/walk-in)
          if (canApprove &&
              !currentJob.isDepartureApproved &&
              !isCompleted &&
              !isPickup)
            _buildApprovalButton(masterDataProvider),

          // 7. Optional quick-done button for yard pickup / walk-in (no truck approval needed)
          if (isPickup && !isCompleted)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _isActionLoading
                    ? null
                    : () => _handleCompletePickup(currentJob, currentUser),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text(
                  'จัดของให้ลูกค้าเรียบร้อยแล้ว',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple.shade700,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // --- UI Helpers ---

  Widget _buildApprovalButton(MasterDataProvider provider) {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton.icon(
        onPressed:
            _isActionLoading ? null : () => _showApprovalDialog(provider),
        icon: const Icon(Icons.verified_user),
        label: const Text('ตรวจสอบและปล่อยรถ', style: TextStyle(fontSize: 18)),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.teal,
          foregroundColor: Colors.white,
        ),
      ),
    );
  }

  Future<void> _showApprovalDialog(MasterDataProvider provider) async {
    List<UserModel> availableStaff = [];
    String? driverLoadError;
    try {
      availableStaff = await UserService().getDrivers();
    } catch (e) {
      driverLoadError = e.toString();
    }

    if (!mounted) return;

    if (driverLoadError != null) {
      SnackbarUtils.showLeft(
        context,
        'ต้องเข้าสู่ระบบ POS ใหม่ก่อนจึงจะโหลดรายชื่อพนักงานได้',
        isError: true,
      );
      return;
    }

    await showApproveDepartureDialog(
      context: context,
      availableStaff: availableStaff,
      vehicles: provider.vehicles,
      initialDriverIds: _selectedDriverIds,
      initialVehicleIds: _selectedVehicleIds,
      onConfirm: (drivers, vehicles) {
        setState(() {
          _selectedDriverIds = drivers;
          _selectedVehicleIds = vehicles;
        });
        _handleApprove();
      },
    );
  }

  Future<void> _handleCompletePickup(Job job, dynamic currentUser) async {
    setState(() => _isActionLoading = true);
    try {
      await Provider.of<JobProvider>(context, listen: false).completePickupJob(
        job,
        currentUser?.uid?.toString() ?? '',
        staffName: currentUser?.name?.toString() ?? '',
      );
      if (!mounted) return;
      SnackbarUtils.showLeft(context, '✅ จัดของให้ลูกค้าเรียบร้อยแล้ว');
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'บันทึกไม่สำเร็จ: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Widget _buildDeliveryTeamList(List<DeliveryTeamItem> team) {
    if (team.isEmpty) return const Text('-');
    return Card(
      child: Column(
        children: team.map((item) {
          final isCar = item.type == 'car' || item.type == 'vehicle';
          return ListTile(
            leading: CircleAvatar(
              backgroundColor:
                  isCar ? Colors.orange.shade100 : Colors.blue.shade100,
              child: Icon(isCar ? Icons.local_shipping : Icons.person,
                  color: isCar ? Colors.orange : Colors.blue),
            ),
            title: Text(item.name),
            subtitle: Text(isCar ? 'ยานพาหนะ' : 'พนักงาน'),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCompleteButton(
    Job job, {
    bool canCompleteWithoutDepartureApproval = false,
  }) {
    final bool isApproved = job.isDepartureApproved;
    final bool isUnpaid = job.isUnpaid;
    final bool canComplete = isApproved || canCompleteWithoutDepartureApproval;

    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton.icon(
        onPressed: !canComplete
            ? null
            : () {
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => CompleteJobForm(job: job)));
              },
        icon: Icon(isUnpaid ? Icons.payments : Icons.check_circle_outline),
        label: Text(
            !canComplete
                ? 'รอ Admin อนุมัติการออกรถ'
                : isUnpaid
                    ? 'ปิดงาน / จัดการยอดเงิน'
                    : 'ปิดงาน / ส่งมอบสินค้า',
            style: const TextStyle(fontSize: 18)),
        style: ElevatedButton.styleFrom(
            backgroundColor: canComplete
                ? (isUnpaid ? Colors.orange.shade700 : Colors.green)
                : Colors.grey,
            foregroundColor: Colors.white),
      ),
    );
  }

  Future<void> _handleApprove() async {
    setState(() => _isActionLoading = true);
    try {
      final masterData =
          Provider.of<MasterDataProvider>(context, listen: false);

      final allStaff = await UserService().getDeliveryStaff();
      if (!mounted) return;

      final List<DeliveryTeamItem> team = [];
      for (var id in _selectedDriverIds) {
        final d = allStaff.firstWhereOrNull((x) => x.uid == id);
        if (d != null) {
          team.add(DeliveryTeamItem(type: 'staff', name: d.name, id: d.uid));
        } else {
          final legacy =
              masterData.deliverers.firstWhereOrNull((x) => x.id == id);
          if (legacy != null) {
            team.add(DeliveryTeamItem(
                type: 'staff', name: legacy.name, id: legacy.id));
          }
        }
      }
      for (var id in _selectedVehicleIds) {
        final v = masterData.vehicles.firstWhereOrNull((x) => x.id == id);
        if (v != null) {
          team.add(DeliveryTeamItem(
              type: 'vehicle',
              name: v.name,
              id: v.id,
              licensePlate: v.licensePlate));
        }
      }

      await Provider.of<JobProvider>(context, listen: false)
          .approveJobDeparture(
        widget.job.id,
        driverIds: _selectedDriverIds,
        vehicleIds: _selectedVehicleIds,
        deliveryTeam: team,
      );

      if (!mounted) return;
      SnackbarUtils.showLeft(context, 'บันทึกข้อมูลและอนุมัติปล่อยรถแล้ว! 🚀');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Error: $e')));
    } finally {
      if (mounted) setState(() => _isActionLoading = false);
    }
  }

  Widget _buildMapButton(String address, GeoPoint? destination) {
    return Container(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: () {
          if (destination != null) {
            _launchGoogleMapsNavigation(
                destination.latitude, destination.longitude);
          } else {
            final String query = Uri.encodeComponent(address);
            final url = Uri.parse(
                'https://www.google.com/maps/dir/?api=1&destination=$query');
            launchUrl(url, mode: LaunchMode.externalApplication);
          }
        },
        icon: const Icon(Icons.map, size: 18),
        label:
            Text(destination != null ? 'นำทางด้วย GPS' : 'ค้นหาแผนที่จากชื่อ'),
        style: TextButton.styleFrom(
            foregroundColor: destination != null ? Colors.green : Colors.blue),
      ),
    );
  }

  Widget _buildProofSection(Job job) {
    final proofLocation = job.proofLocation;
    final proofImage = job.proofImage ?? job.billImageUrl;
    final hasImage = proofImage != null && proofImage.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasImage)
          GestureDetector(
            onTap: () => _openImage(proofImage),
            child: Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: proofImage.startsWith('http://') ||
                          proofImage.startsWith('https://')
                      ? Image.network(
                          proofImage,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              _buildProofErrorWidget(),
                        )
                      : (File(proofImage).existsSync()
                          ? Image.file(
                              File(proofImage),
                              height: 200,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  _buildProofErrorWidget(),
                            )
                          : _buildProofErrorWidget()),
                ),
                const Icon(Icons.zoom_in,
                    color: Colors.white,
                    size: 40,
                    shadows: [Shadow(blurRadius: 5, color: Colors.black)]),
              ],
            ),
          )
        else
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.image_not_supported,
                    size: 40, color: Colors.grey.shade400),
                const SizedBox(height: 8),
                Text('ไม่มีรูปหลักฐาน',
                    style: TextStyle(color: Colors.grey.shade600)),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (proofLocation != null)
          TextButton.icon(
            onPressed: () => _viewProofLocation(proofLocation),
            icon: const Icon(Icons.location_on, color: Colors.red),
            label: Text(
                'ดูจุดที่ส่งงาน (${proofLocation.latitude.toStringAsFixed(5)}, ${proofLocation.longitude.toStringAsFixed(5)})'),
          ),
      ],
    );
  }

  Widget _buildProofErrorWidget() {
    return Container(
      height: 200,
      width: double.infinity,
      color: Colors.grey[300],
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image, size: 50, color: Colors.grey),
          SizedBox(height: 8),
          Text('รูปภาพไม่สมบูรณ์', style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
    );
  }
}
