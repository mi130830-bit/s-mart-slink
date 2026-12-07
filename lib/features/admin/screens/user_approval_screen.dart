// ไฟล์: lib/screens/admin/user_approval_screen.dart

import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:s_link/features/auth/models/user.dart';
// import '../../models/user_role.dart'; // ถ้าจำเป็นต้องใช้ Enum

class UserApprovalScreen extends StatelessWidget {
  const UserApprovalScreen({super.key});

  // ฟังก์ชันอัปเดต Role (อนุมัติ) พร้อมผูกสิทธิ์เข้ากลุ่มส่งของของระบบ
  Future<void> _updateUserRole(
      BuildContext context, String uid, String newRole, String userName) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
      batch.update(userRef, {
        'role': newRole,
      });

      // ซิงค์เข้าตาราง deliverers เพื่อดึงข้อมูลไปใช้จัดส่ง/นับสถิติ (เฉพาะพนักงานส่งของ/หน้าร้าน)
      final delivererRef = FirebaseFirestore.instance.collection('deliverers').doc(uid);
      if (newRole == 'driver' || newRole == 'requester' || newRole == 'cashier') {
        batch.set(delivererRef, {
          'name': userName,
          'isActive': true,
        }, SetOptions(merge: true));
      } else {
        batch.delete(delivererRef);
      }

      await batch.commit();
      
      if (context.mounted) {
        SnackbarUtils.showLeft(context, 'อนุมัติเรียบร้อย!');
      }
    } catch (e) {
      if (context.mounted) {
        SnackbarUtils.showLeft(context, 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('อนุมัติพนักงานใหม่ (Legacy Firebase)'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: Colors.amber.shade50,
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ระบบหลักอยู่ที่ POS Desktop (MySQL): บัญชีพนักงานและสิทธิ์ (Role) จัดการที่เครื่อง POS เป็นหลัก หน้านี้ใช้ดู/เคลียร์บัญชีค้างอนุมัติเดิมใน Firebase เท่านั้น',
                    style: TextStyle(fontSize: 12.5, color: Colors.amber.shade900),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
        // Query ดึงเฉพาะคนที่ role == 'pending'
        stream: FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'pending')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline,
                      size: 80, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  const Text('ไม่มีรายการรออนุมัติ',
                      style: TextStyle(fontSize: 18, color: Colors.grey)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final user = UserModel.fromFirestore(docs[index]);

              return Card(
                elevation: 3,
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.person_outline,
                              size: 40, color: Colors.teal),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(user.name,
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold)),
                                Text('Username: ${user.email.replaceAll('@s-link.local', '')}',
                                    style: const TextStyle(color: Colors.grey)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      const Text('เลือกตำแหน่งเพื่ออนุมัติ:',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _updateUserRole(context, user.uid, 'driver', user.name),
                                  icon: const Icon(Icons.local_shipping),
                                  label: const Text('Driver'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blue,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _updateUserRole(
                                      context, user.uid, 'cashier', user.name),
                                  icon: const Icon(Icons.assignment_ind),
                                  label: const Text('Cashier'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.orange,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _updateUserRole(context, user.uid, 'hr', user.name),
                                  icon: const Icon(Icons.group),
                                  label: const Text('HR'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.purple,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _updateUserRole(
                                      context, user.uid, 'gas_station', user.name),
                                  icon: const Icon(Icons.local_gas_station),
                                  label: const Text('Gas Station'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.teal,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _updateUserRole(
                                      context, user.uid, 'admin', user.name),
                                  icon: const Icon(Icons.admin_panel_settings),
                                  label: const Text('Admin (ผู้ดูแลระบบ)'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.redAccent,
                                    foregroundColor: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
          ),
        ],
      ),
    );
  }
}
