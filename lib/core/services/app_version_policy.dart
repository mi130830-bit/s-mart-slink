import '../../features/auth/models/user_role.dart';

/// A global floor applies to every role. A force flag targets a release,
/// never forces the already-current release to update itself again.
class AppVersionPolicy {
  static int? parseBuild(dynamic value) {
    final parsed = value is int ? value : int.tryParse(value?.toString() ?? '');
    return parsed != null && parsed > 0 ? parsed : null;
  }

  static int minimumBuild(Map<String, dynamic> data, UserRole? role) {
    final global = parseBuild(data['min_required_build_number']) ?? 140;
    final key = switch (role) {
      UserRole.driver => 'driver',
      UserRole.requester => 'requester',
      UserRole.admin => 'admin',
      UserRole.gasStation => 'gas_station',
      UserRole.hr => 'hr',
      _ => null,
    };
    final roleMin = key == null
        ? global
        : parseBuild(data['min_${key}_version']) ??
            parseBuild(data['min_${key}_build_number']) ??
            global;
    var minimum = roleMin > global ? roleMin : global;
    if (data['force_update_all'] == true) {
      final latest = parseBuild(data['latest_build_number']) ?? minimum;
      if (latest > minimum) minimum = latest;
    }
    return minimum;
  }
}
