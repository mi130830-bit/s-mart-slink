import '../../features/auth/models/user_role.dart';

/// กำหนดนโยบายการตรวจสอบเวอร์ชันและบังคับอัปเดต (Force Update Policy)
/// บังคับอัปเดตเฉพาะ 3 บทบาท: ADMIN, HR, และ REQUESTER เท่านั้น
/// บทบาทอื่น (เช่น DRIVER, GAS_STATION) จะไม่ถูกบังคับอัปเดต เพื่อความคล่องตัวในการปฏิบัติงาน
class AppVersionPolicy {
  /// ตรวจสอบว่าบทบาทนี้ต้องถูกบังคับอัปเดตหรือไม่
  static bool shouldEnforceUpdate(UserRole? role) {
    if (role == null) return false;
    return role == UserRole.admin ||
        role == UserRole.hr ||
        role == UserRole.requester;
  }

  static int? parseBuild(dynamic value) {
    final parsed = value is int ? value : int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed > 0 ? parsed : null;
  }

  static int minimumBuild(Map<String, dynamic> data, UserRole? role) {
    // 🚚 หากไม่ใช่ Admin, HR หรือ Requester (เช่น Driver, Gas Station) -> ไม่บังคับอัปเดต (คืนค่า 0)
    if (!shouldEnforceUpdate(role)) {
      return 0;
    }

    final global = parseBuild(data['min_required_build_number']) ?? 140;
    final key = switch (role) {
      UserRole.requester => 'cashier',
      UserRole.admin => 'admin',
      UserRole.hr => 'hr',
      _ => null,
    };
    final legacyKey = role == UserRole.requester ? 'requester' : null;
    final roleMin = key == null
        ? global
        : parseBuild(data['min_${key}_version']) ??
            parseBuild(data['min_${key}_build_number']) ??
            (legacyKey == null
                ? null
                : parseBuild(data['min_${legacyKey}_version']) ??
                    parseBuild(data['min_${legacyKey}_build_number'])) ??
            global;
    var minimum = roleMin > global ? roleMin : global;
    if (data['force_update_all'] == true) {
      final latest = parseBuild(data['latest_build_number']) ?? minimum;
      if (latest > minimum) minimum = latest;
    }
    return minimum;
  }
}
