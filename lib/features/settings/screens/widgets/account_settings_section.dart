import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';

class AccountSettingsSection extends StatelessWidget {
  final UserModel? user;
  final bool isAdmin;
  final bool isDriver;

  const AccountSettingsSection({
    super.key,
    required this.user,
    required this.isAdmin,
    required this.isDriver,
  });

  String _roleLabel({required bool isAdmin, required bool isDriver}) {
    if (user == null) return 'ไม่ทราบ (Unknown)';
    return switch (user!.role) {
      UserRole.admin     => 'ผู้ดูแลระบบ (Admin)',
      UserRole.driver    => 'คนขับรถ (Driver)',
      UserRole.requester => 'Cashier (พนักงานหน้าร้าน)',
      UserRole.hr        => 'HR / ฝ่ายบุคคล',
      UserRole.gasStation => 'เด็กปั๊ม (Gas Station)',
      UserRole.pending   => 'รออนุมัติ (Pending)',
      UserRole.unknown   => 'ไม่ทราบ (Unknown)',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 30),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.teal.shade700, Colors.teal.shade400],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.teal.withValues(alpha: 0.3),
            spreadRadius: 2,
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Stack(
            alignment: Alignment.bottomRight,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      spreadRadius: 1,
                      blurRadius: 5,
                    )
                  ],
                ),
                child: CircleAvatar(
                  radius: 50,
                  backgroundColor: Colors.grey.shade200,
                  child: Text(
                    user?.name.substring(0, 1).toUpperCase() ?? 'U',
                    style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal.shade800),
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  SnackbarUtils.showLeft(
                    context,
                    'ข้อมูลชื่อและสิทธิ์พนักงานซิงค์จากโปรแกรม POS Desktop เป็นหลัก กรุณาแก้ไขที่เครื่อง POS',
                  );
                },
                child: Tooltip(
                  message: 'แก้ไขข้อมูลพนักงานได้ที่โปรแกรม POS Desktop',
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.info_outline, size: 20, color: Colors.teal),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            user?.name ?? 'User Name',
            style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white),
          ),
          Text(
            user?.email ?? 'No Email',
            style: TextStyle(fontSize: 14, color: Colors.teal.shade100),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Icon(isAdmin ? Icons.admin_panel_settings : Icons.person,
                        size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      _roleLabel(isAdmin: isAdmin, isDriver: isDriver),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.greenAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text('ออนไลน์',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
