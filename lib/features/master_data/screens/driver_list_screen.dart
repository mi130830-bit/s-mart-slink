// ไฟล์: lib/screens/master_data/driver_list_screen.dart

import 'package:flutter/material.dart';
import 'package:s_link/features/auth/services/user_service.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/utils/snackbar_utils.dart';

class DriverListScreen extends StatefulWidget {
  const DriverListScreen({super.key});

  @override
  State<DriverListScreen> createState() => _DriverListScreenState();
}

class _DriverListScreenState extends State<DriverListScreen> {
  final UserService _userService = UserService();
  List<UserModel> _users = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoading = true);
    try {
      final list = await _userService.getAllUsers();
      if (!mounted) return;
      setState(() {
        _users = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (mounted) {
        SnackbarUtils.showLeft(context, 'โหลดข้อมูลพนักงานไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('รายชื่อพนักงานจาก POS'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadUsers,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _users.isEmpty
              ? const Center(child: Text('ยังไม่มีข้อมูลพนักงาน'))
              : ListView.builder(
                  itemCount: _users.length,
                  itemBuilder: (ctx, i) {
                    final user = _users[i];
                    String roleLabel = user.role.name;
                    IconData roleIcon = Icons.person;
                    Color roleColor = Colors.grey;

                    switch (user.role) {
                      case UserRole.admin:
                        roleLabel = 'Admin (ผู้ดูแลระบบ)';
                        roleIcon = Icons.admin_panel_settings;
                        roleColor = Colors.red;
                        break;
                      case UserRole.requester:
                        roleLabel = 'Requester (พนักงานหน้าร้าน)';
                        roleIcon = Icons.assignment_ind;
                        roleColor = Colors.orange;
                        break;
                      case UserRole.driver:
                        roleLabel = 'Driver (พนักงานขับรถ)';
                        roleIcon = Icons.local_shipping;
                        roleColor = Colors.blue;
                        break;
                      case UserRole.hr:
                        roleLabel = 'HR (ฝ่ายบุคคล)';
                        roleIcon = Icons.group;
                        roleColor = Colors.purple;
                        break;
                      case UserRole.gasStation:
                        roleLabel = 'Gas Station (เด็กปั้ม)';
                        roleIcon = Icons.local_gas_station;
                        roleColor = Colors.teal;
                        break;
                      case UserRole.pending:
                        roleLabel = 'Pending (รออนุมัติ)';
                        roleIcon = Icons.hourglass_empty;
                        roleColor = Colors.amber;
                        break;
                      default:
                        roleLabel = 'ไม่ระบุ';
                        roleIcon = Icons.person;
                        roleColor = Colors.grey;
                    }

                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: roleColor.withValues(alpha: 0.2),
                          child: Icon(roleIcon, color: roleColor),
                        ),
                        title: Text(user.name),
                        subtitle: Text('สิทธิ์: $roleLabel\nรหัสพนักงาน: ${user.employeeId ?? '-'}'),
                        isThreeLine: true,
                        trailing: const Tooltip(
                          message: 'แก้ไขข้อมูลและปิดใช้งานพนักงานจาก POS',
                          child: Icon(Icons.info_outline),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
