import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/dashboard/widgets/pickup_job_card.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';

class PickupScreen extends StatefulWidget {
  const PickupScreen({super.key});

  @override
  State<PickupScreen> createState() => _PickupScreenState();
}

class _PickupScreenState extends State<PickupScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Refresh UI every minute to update countdown timers
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('รายการรับสินค้าเอง / Walk-in'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 1,
      ),
      body: Consumer<JobProvider>(
        builder: (context, jobProvider, _) {
          if (jobProvider.isLoading && jobProvider.pendingJobs.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (jobProvider.pendingJobsError != null &&
              jobProvider.activeYardPickupJobs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 48, color: Colors.red),
                  const SizedBox(height: 16),
                  Text('เกิดข้อผิดพลาด: ${jobProvider.pendingJobsError}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => jobProvider.refreshStreams(),
                    child: const Text('ลองใหม่'),
                  )
                ],
              ),
            );
          }

          final jobs = jobProvider.activeYardPickupJobs;

          if (jobs.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => jobProvider.refreshStreams(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(height: MediaQuery.of(context).size.height * 0.25),
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shopping_bag_outlined,
                            size: 64, color: Colors.grey[300]),
                        const SizedBox(height: 16),
                        Text(
                          'ไม่มีรายการลูกค้ารับสินค้า',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => jobProvider.refreshStreams(),
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: jobs.length,
              separatorBuilder: (ctx, i) => const Divider(),
              itemBuilder: (context, index) => PickupJobCard(job: jobs[index]),
            ),
          );
        },
      ),
    );
  }
}
