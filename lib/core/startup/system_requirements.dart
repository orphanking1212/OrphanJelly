import 'package:flutter/foundation.dart' show kIsWeb;
import '../browser.dart';
import '../platform.dart';
import '../settings/app_settings.dart';

enum SystemCheckStatus { ok, warning, unavailable }

class SystemCheckResult {
  final String id;
  final String title;
  final String detail;
  final SystemCheckStatus status;

  const SystemCheckResult({
    required this.id,
    required this.title,
    required this.detail,
    required this.status,
  });
}

/// Raw facts collected from the current device. Kept separate from the
/// platform probes so recommendation/check logic is deterministic in tests.
class SystemFacts {
  final String os;
  final String architecture;
  final int cpuCores;
  final int? memoryMb;
  final bool? hasRenderNode;
  final bool? hasDisplaySession;
  final bool? storageWritable;
  final bool? hasNetwork;

  const SystemFacts({
    required this.os,
    required this.architecture,
    required this.cpuCores,
    required this.memoryMb,
    required this.hasRenderNode,
    required this.hasDisplaySession,
    required this.storageWritable,
    required this.hasNetwork,
  });
}

class SystemReport {
  final String platformLabel;
  final String architectureLabel;
  final int cpuCores;
  final int? memoryMb;
  final List<SystemCheckResult> checks;
  final HardwareDecodeMode recommendedHardwareDecode;
  final int recommendedVideoEnhance;

  const SystemReport({
    required this.platformLabel,
    required this.architectureLabel,
    required this.cpuCores,
    required this.memoryMb,
    required this.checks,
    required this.recommendedHardwareDecode,
    required this.recommendedVideoEnhance,
  });

  bool get hasWarnings =>
      checks.any((check) => check.status == SystemCheckStatus.warning);

  /// Pure policy: turn collected facts into user-facing checks and the
  /// playback defaults that suit this device.
  factory SystemReport.fromFacts(SystemFacts facts) {
    final os = facts.os.toLowerCase();
    const supportedOs = {'linux', 'windows', 'macos', 'android', 'ios'};
    const osLabels = {
      'linux': 'Linux',
      'windows': 'Windows',
      'macos': 'macOS',
      'android': 'Android',
      'ios': 'iOS',
    };
    final platformLabel = osLabels[os] ?? (os.isEmpty ? 'Unknown' : os);
    final archRaw = facts.architecture.trim();
    final architectureLabel = archRaw.isEmpty || archRaw == 'unknown'
        ? 'unknown'
        : archRaw.split('.').last.split('_').last;
    final osSupported = supportedOs.contains(os);

    final checks = <SystemCheckResult>[];
    checks.add(SystemCheckResult(
      id: 'os',
      title: 'Operating system',
      detail: osSupported
          ? '$platformLabel is supported.'
          : 'This operating system has not been tested. Playback may still work.',
      status: osSupported ? SystemCheckStatus.ok : SystemCheckStatus.warning,
    ));

    final is64Bit = archRaw.toLowerCase().contains('64');
    checks.add(SystemCheckResult(
      id: 'architecture',
      title: 'Architecture',
      detail: architectureLabel == 'unknown'
          ? 'Could not determine the CPU architecture.'
          : is64Bit
              ? '$architectureLabel (64-bit) is supported.'
              : '$architectureLabel is 32-bit. 64-bit is recommended for HD playback.',
      status: architectureLabel == 'unknown'
          ? SystemCheckStatus.unavailable
          : is64Bit
              ? SystemCheckStatus.ok
              : SystemCheckStatus.warning,
    ));

    final cores = facts.cpuCores;
    checks.add(SystemCheckResult(
      id: 'cpu',
      title: 'Processor',
      detail: cores <= 0
          ? 'Could not determine the number of CPU cores.'
          : cores < 2
              ? '$cores logical core detected. 2 or more are recommended.'
              : '$cores logical cores available.',
      status: cores <= 0
          ? SystemCheckStatus.unavailable
          : cores < 2
              ? SystemCheckStatus.warning
              : SystemCheckStatus.ok,
    ));

    final memory = facts.memoryMb;
    checks.add(SystemCheckResult(
      id: 'memory',
      title: 'Memory',
      detail: memory == null
          ? 'Memory could not be detected on this system.'
          : memory < 2048
              ? '${_formatMemory(memory)} detected. 2 GB or more is recommended for HD playback.'
              : '${_formatMemory(memory)} available.',
      status: memory == null
          ? SystemCheckStatus.unavailable
          : memory < 2048
              ? SystemCheckStatus.warning
              : SystemCheckStatus.ok,
    ));

    if (os == 'linux') {
      final renderNode = facts.hasRenderNode;
      checks.add(SystemCheckResult(
        id: 'graphics',
        title: 'Graphics & hardware decoding',
        detail: renderNode == true
            ? 'VAAPI render node detected. Hardware decoding and video polish are available.'
            : renderNode == false
                ? 'No GPU render node detected. Software decoding will be used.'
                : 'Could not inspect GPU devices. Automatic decoding is recommended.',
        status: renderNode == true
            ? SystemCheckStatus.ok
            : renderNode == false
                ? SystemCheckStatus.warning
                : SystemCheckStatus.unavailable,
      ));
    } else if (osSupported) {
      checks.add(SystemCheckResult(
        id: 'graphics',
        title: 'Graphics & hardware decoding',
        detail:
            'Hardware decoding can be negotiated automatically on $platformLabel.',
        status: SystemCheckStatus.ok,
      ));
    } else {
      checks.add(const SystemCheckResult(
        id: 'graphics',
        title: 'Graphics & hardware decoding',
        detail:
            'Hardware decoding support could not be checked on this system.',
        status: SystemCheckStatus.unavailable,
      ));
    }

    final display = facts.hasDisplaySession;
    final mobile = os == 'android' || os == 'ios';
    checks.add(SystemCheckResult(
      id: 'display',
      title: 'Display',
      detail: display == null
          ? 'Display session could not be checked.'
          : display
              ? mobile
                  ? 'Touch display ready.'
                  : 'Desktop display session detected.'
              : 'No desktop display session detected. Run OrphanJelly from a graphical session.',
      status: display == null
          ? SystemCheckStatus.unavailable
          : display
              ? SystemCheckStatus.ok
              : SystemCheckStatus.warning,
    ));

    final storage = facts.storageWritable;
    checks.add(SystemCheckResult(
      id: 'storage',
      title: 'Storage',
      detail: storage == null
          ? 'Temporary storage could not be checked.'
          : storage
              ? 'Temporary storage is writable for cache and playback data.'
              : 'Temporary storage is not writable. Playback and caching may fail.',
      status: storage == null
          ? SystemCheckStatus.unavailable
          : storage
              ? SystemCheckStatus.ok
              : SystemCheckStatus.warning,
    ));

    final network = facts.hasNetwork;
    checks.add(SystemCheckResult(
      id: 'network',
      title: 'Network',
      detail: network == null
          ? 'Network interfaces could not be inspected.'
          : network
              ? 'Network interface detected.'
              : 'No active network interface detected. A local Jellyfin server may still work.',
      status: network == null
          ? SystemCheckStatus.unavailable
          : network
              ? SystemCheckStatus.ok
              : SystemCheckStatus.warning,
    ));

    final HardwareDecodeMode recommendedHardware;
    if (os == 'linux') {
      recommendedHardware = facts.hasRenderNode == true
          ? HardwareDecodeMode.vaapiCopy
          : facts.hasRenderNode == false
              ? HardwareDecodeMode.off
              : HardwareDecodeMode.auto;
    } else if (osSupported) {
      recommendedHardware = HardwareDecodeMode.auto;
    } else {
      recommendedHardware = HardwareDecodeMode.off;
    }

    final lowEnd =
        (cores > 0 && cores < 2) || (memory != null && memory < 2048);
    final recommendedVideo = lowEnd ? 1 : 2;

    return SystemReport(
      platformLabel: platformLabel,
      architectureLabel: architectureLabel,
      cpuCores: cores,
      memoryMb: memory,
      checks: checks,
      recommendedHardwareDecode: recommendedHardware,
      recommendedVideoEnhance: recommendedVideo,
    );
  }

  static String _formatMemory(int mb) {
    if (mb >= 1024) return '${(mb / 1024).toStringAsFixed(1)} GB';
    return '$mb MB';
  }
}

/// Inspects the current device using only cross-platform Dart APIs. Probes are
/// best-effort: a failed probe becomes an "unavailable" check, never a crash.
class SystemRequirementsService {
  const SystemRequirementsService();

  Future<SystemReport> inspect() async {
    if (kIsWeb) return _browser();
    final os = Platform.operatingSystem;
    final memoryMb = await _detectMemoryMb();
    final hasRenderNode = Platform.isLinux ? _hasLinuxRenderNode() : null;
    final hasDisplay = _detectDisplaySession();
    final storageWritable = await _probeWritableStorage();
    final hasNetwork = await _probeNetwork();

    return SystemReport.fromFacts(SystemFacts(
      os: os,
      architecture: _currentArchitecture(),
      cpuCores: Platform.numberOfProcessors,
      memoryMb: memoryMb,
      hasRenderNode: hasRenderNode,
      hasDisplaySession: hasDisplay,
      storageWritable: storageWritable,
      hasNetwork: hasNetwork,
    ));
  }

  /// A browser hides the device, but can say what it plays.
  SystemReport _browser() {
    SystemCheckResult check(String id, String title, bool ok, String yes, String no) =>
        SystemCheckResult(
          id: id,
          title: title,
          detail: ok ? yes : no,
          status: ok
              ? SystemCheckStatus.ok
              : id == 'hevc'
                  ? SystemCheckStatus.unavailable
                  : SystemCheckStatus.warning,
        );
    return SystemReport(
      platformLabel: browserName,
      architectureLabel: 'web',
      cpuCores: Platform.numberOfProcessors,
      memoryMb: null,
      checks: [
        check('video', 'Standard video (H.264)',
            browserPlays('video/mp4; codecs="avc1.640028"'),
            'Plays as it is.', 'Not supported by this browser.'),
        check('hevc', 'HEVC / 4K HDR video',
            browserPlays('video/mp4; codecs="hvc1.2.4.L153.B0"'),
            'Plays as it is.', 'Your Jellyfin server converts it for you.'),
      ],
      recommendedHardwareDecode: HardwareDecodeMode.auto,
      recommendedVideoEnhance: 0,
    );
  }

  String _currentArchitecture() {
    try {
      return Abi.current().toString().split('.').last;
    } catch (_) {
      return 'unknown';
    }
  }

  Future<int?> _detectMemoryMb() async {
    try {
      if (Platform.isLinux || Platform.isAndroid) {
        final info = File('/proc/meminfo');
        if (!await info.exists()) return null;
        final lines = await info.readAsLines();
        for (final line in lines) {
          if (!line.startsWith('MemTotal:')) continue;
          final match = RegExp(r'\d+').firstMatch(line);
          final kb = match == null ? null : int.tryParse(match.group(0)!);
          if (kb != null) return kb ~/ 1024;
        }
        return null;
      }
      if (Platform.isMacOS) {
        final result = await Process.run('sysctl', ['-n', 'hw.memsize'])
            .timeout(const Duration(seconds: 2));
        final bytes = int.tryParse('${result.stdout}'.trim());
        if (bytes != null) return bytes ~/ (1024 * 1024);
        return null;
      }
      if (Platform.isWindows) {
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          '(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory',
        ]).timeout(const Duration(seconds: 3));
        final bytes = int.tryParse('${result.stdout}'.trim());
        if (bytes != null) return bytes ~/ (1024 * 1024);
      }
    } catch (_) {}
    return null;
  }

  bool? _hasLinuxRenderNode() {
    try {
      final dri = Directory('/dev/dri');
      if (!dri.existsSync()) return false;
      return dri.listSync().any((entry) {
        final name = entry.path.split('/').last;
        return name.startsWith('renderD');
      });
    } catch (_) {
      return null;
    }
  }

  bool? _detectDisplaySession() {
    if (Platform.isLinux) {
      final env = Platform.environment;
      return (env['DISPLAY']?.isNotEmpty ?? false) ||
          (env['WAYLAND_DISPLAY']?.isNotEmpty ?? false);
    }
    if (Platform.isWindows ||
        Platform.isMacOS ||
        Platform.isAndroid ||
        Platform.isIOS) {
      return true;
    }
    return null;
  }

  Future<bool?> _probeWritableStorage() async {
    try {
      final dir = Directory.systemTemp;
      if (!await dir.exists()) return false;
      final probe = File(
        '${dir.path}${Platform.pathSeparator}orphanjelly_probe_$pid.tmp',
      );
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return null;
    }
  }

  Future<bool?> _probeNetwork() async {
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        type: InternetAddressType.any,
      ).timeout(const Duration(seconds: 2));
      return interfaces.isNotEmpty;
    } catch (_) {
      return null;
    }
  }
}
