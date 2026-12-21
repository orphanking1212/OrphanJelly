import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/providers/settings_provider.dart';
import 'package:orphanjelly/core/startup/startup_repository.dart';
import 'package:orphanjelly/core/startup/system_requirements.dart';
import 'package:shared_preferences/shared_preferences.dart';

SystemFacts _facts({
  String os = 'linux',
  String architecture = 'linux_x64',
  int cores = 8,
  int? memoryMb = 8192,
  bool? renderNode = true,
  bool? display = true,
  bool? storage = true,
  bool? network = true,
}) =>
    SystemFacts(
      os: os,
      architecture: architecture,
      cpuCores: cores,
      memoryMb: memoryMb,
      hasRenderNode: renderNode,
      hasDisplaySession: display,
      storageWritable: storage,
      hasNetwork: network,
    );

SystemCheckResult _check(SystemReport report, String id) =>
    report.checks.firstWhere((c) => c.id == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SystemReport.fromFacts', () {
    test('capable Linux machine passes all checks with VAAPI copy', () {
      final report = SystemReport.fromFacts(_facts());
      expect(report.platformLabel, 'Linux');
      expect(report.architectureLabel, 'x64');
      expect(report.hasWarnings, isFalse);
      expect(
          report.checks.every((c) => c.status == SystemCheckStatus.ok), isTrue);
      expect(report.recommendedHardwareDecode, HardwareDecodeMode.vaapiCopy);
      expect(report.recommendedVideoEnhance, 2);
    });

    test('Linux without a render node falls back to software decoding', () {
      final report = SystemReport.fromFacts(_facts(renderNode: false));
      expect(_check(report, 'graphics').status, SystemCheckStatus.warning);
      expect(report.hasWarnings, isTrue);
      expect(report.recommendedHardwareDecode, HardwareDecodeMode.off);
    });

    test('low-memory or single-core machines get lighter video polish', () {
      final report = SystemReport.fromFacts(_facts(cores: 1, memoryMb: 1024));
      expect(_check(report, 'cpu').status, SystemCheckStatus.warning);
      expect(_check(report, 'memory').status, SystemCheckStatus.warning);
      expect(report.recommendedVideoEnhance, 1);
    });

    test('Windows, macOS and mobile recommend automatic decoding', () {
      for (final os in ['windows', 'macos', 'android', 'ios']) {
        final arch = os == 'windows'
            ? 'windows_x64'
            : os == 'macos'
                ? 'macos_arm64'
                : '${os}_arm64';
        final report = SystemReport.fromFacts(
          _facts(os: os, architecture: arch, renderNode: null),
        );
        expect(report.recommendedHardwareDecode, HardwareDecodeMode.auto,
            reason: os);
        expect(report.checks, isNotEmpty);
      }
    });

    test('unknown platforms and failed probes warn instead of crashing', () {
      final report = SystemReport.fromFacts(_facts(
        os: 'fuchsia',
        architecture: 'unknown',
        cores: 0,
        memoryMb: null,
        renderNode: null,
        display: null,
        storage: null,
        network: null,
      ));
      expect(report.hasWarnings, isTrue);
      expect(_check(report, 'os').status, SystemCheckStatus.warning);
      expect(
          _check(report, 'architecture').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'cpu').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'memory').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'display').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'storage').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'network').status, SystemCheckStatus.unavailable);
      expect(report.recommendedHardwareDecode, HardwareDecodeMode.off);
    });

    test('missing memory or network is informational, not blocking', () {
      final report = SystemReport.fromFacts(
        _facts(memoryMb: null, network: null),
      );
      expect(_check(report, 'memory').status, SystemCheckStatus.unavailable);
      expect(_check(report, 'network').status, SystemCheckStatus.unavailable);
      expect(report.recommendedHardwareDecode, HardwareDecodeMode.vaapiCopy);
    });
  });

  group('SystemRequirementsService', () {
    test('inspects the current device without throwing', () async {
      final report = await const SystemRequirementsService().inspect();
      expect(report.checks, isNotEmpty);
      expect(
        report.checks.map((c) => c.id),
        containsAll([
          'os',
          'architecture',
          'cpu',
          'memory',
          'graphics',
          'display',
          'storage',
          'network',
        ]),
      );
      expect(HardwareDecodeMode.values,
          contains(report.recommendedHardwareDecode));
      expect(report.recommendedVideoEnhance, inInclusiveRange(1, 2));
    });
  });

  group('SharedPreferencesStartupRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('tracks first-run completion and can be reset', () async {
      final repo = SharedPreferencesStartupRepository();
      expect(await repo.isOnboardingComplete(), isFalse);
      await repo.markOnboardingComplete();
      expect(await repo.isOnboardingComplete(), isTrue);
      await repo.resetOnboarding();
      expect(await repo.isOnboardingComplete(), isFalse);
    });
  });
}
