import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/core/services/app_version_policy.dart';
import 'package:s_link/features/auth/models/user_role.dart';

void main() {
  test('global floor applies to every role even with older role settings', () {
    final data = {
      'min_required_build_number': 145,
      'min_admin_version': 143,
      'min_driver_version': 142
    };
    for (final role in UserRole.values) {
      expect(AppVersionPolicy.minimumBuild(data, role), 145);
    }
    expect(AppVersionPolicy.minimumBuild(data, null), 145);
  });
  test('force all targets latest build without trapping updated users', () {
    final minimum = AppVersionPolicy.minimumBuild({
      'force_update_all': true,
      'latest_build_number': 145,
      'min_required_build_number': 142
    }, UserRole.driver);
    expect(144 < minimum, true);
    expect(145 < minimum, false);
    expect(146 < minimum, false);
  });
  test('higher role minimum is preserved and numeric strings supported', () {
    expect(
        AppVersionPolicy.minimumBuild(
            {'min_required_build_number': '145', 'min_hr_version': '146'},
            UserRole.hr),
        146);
  });
  test('malformed or absent settings preserve existing fallback', () {
    expect(
        AppVersionPolicy.minimumBuild({
          'force_update_all': true,
          'latest_build_number': 'bad',
          'min_admin_version': -1
        }, UserRole.admin),
        140);
  });
}
