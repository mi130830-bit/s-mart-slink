import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/core/services/app_version_policy.dart';
import 'package:s_link/features/auth/models/user_role.dart';

void main() {
  test('shouldEnforceUpdate returns true only for admin, hr, requester', () {
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.admin), true);
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.hr), true);
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.requester), true);

    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.driver), false);
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.gasStation), false);
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.pending), false);
    expect(AppVersionPolicy.shouldEnforceUpdate(UserRole.unknown), false);
    expect(AppVersionPolicy.shouldEnforceUpdate(null), false);
  });

  test('driver and other non-enforced roles never receive force update minimum', () {
    final data = {
      'min_required_build_number': 150,
      'latest_build_number': 153,
      'force_update_all': true,
      'min_driver_version': 153,
    };
    expect(AppVersionPolicy.minimumBuild(data, UserRole.driver), 0);
    expect(AppVersionPolicy.minimumBuild(data, UserRole.gasStation), 0);
    expect(AppVersionPolicy.minimumBuild(data, null), 0);
  });

  test('admin, hr, and requester enforce update when build is below requirement', () {
    final data = {
      'min_required_build_number': 148,
      'min_admin_version': 150,
      'min_hr_version': 150,
      'min_requester_version': 150,
    };
    expect(AppVersionPolicy.minimumBuild(data, UserRole.admin), 150);
    expect(AppVersionPolicy.minimumBuild(data, UserRole.hr), 150);
    expect(AppVersionPolicy.minimumBuild(data, UserRole.requester), 150);
  });
}
