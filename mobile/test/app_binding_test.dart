import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sim_racing_controller/app_binding.dart';
import 'package:sim_racing_controller/features/drive/presentation/drive_theme.dart';

void main() {
  test('ApexLinkWidgetsBinding follows DriveMotion.motionEnabled', () {
    final binding = ApexLinkWidgetsBinding.ensureInitialized();
    expect(binding, isA<ApexLinkWidgetsBinding>());
    expect(SemanticsBinding.instance, same(binding));

    final previous = DriveMotion.motionEnabled;
    addTearDown(() => DriveMotion.motionEnabled = previous);

    DriveMotion.motionEnabled = true;
    expect(SemanticsBinding.instance.disableAnimations, isFalse);

    DriveMotion.motionEnabled = false;
    expect(SemanticsBinding.instance.disableAnimations, isTrue);

    // Calling ensureInitialized repeatedly returns the same binding instance.
    expect(ApexLinkWidgetsBinding.ensureInitialized(), same(binding));
  });
}
