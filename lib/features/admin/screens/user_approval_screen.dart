// ไฟล์: lib/features/admin/screens/user_approval_screen.dart

import 'package:flutter/material.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/services/user_service.dart';

class UserApprovalScreen extends StatefulWidget {
  const UserApprovalScreen({super.key});

  @override
  State<UserApprovalScreen> createState() => _UserApprovalScreenState();
}

class _UserApprovalScreenState extends State<UserApprovalScreen> {
  final UserService _userService = UserService();
  late Future<List<UserModel>> _employeesFuture;

  @override
  void initState() {
    super.initState();
    _employeesFuture = _userService.getAllUsers();
  }

  void _reload() {
    setState(() {
      _employeesFuture = _userService.getAllUsers();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('รายชื่อพนักงานในระบบ (POS SQL)'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: Colors.teal.shade50,
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.teal.shade800, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'ระบบหลักอยู่ที่ POS Desktop (MySQL): กรุณาเพิ่ม แก้ไข หรือกำหนดตำแหน่ง (Role) พนักงานที่เครื่อง POS เป็นหลัก ข้อมูลที่นี่ซิงค์ตรงจาก MySQL 100%',
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.teal.shade900),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<UserModel>>(
              future: _employeesFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('เกิดข้อผิดพลาด: ${snapshot.error}'));
                }
                final users = snapshot.data ?? [];
                if (users.isEmpty) {
                  return const Center(
                    child: Text('ไม่พบรายชื่อพนักงานในระบบ POS'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: users.length,
                    itemBuilder: (context, index) {
                      final user = users[index];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading:
                              const CircleAvatar(child: Icon(Icons.person)),
                          title: Text(user.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(
                              'ตำแหน่ง: ${user.role.name} | ID: ${user.employeeId ?? user.uid}'),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
