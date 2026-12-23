export 'dart:io' hide Platform, pid;

const int pid = 0;

class Platform {
  static const isAndroid = false;
  static const isIOS = false;
  static const isLinux = false;
  static const isWindows = false;
  static const isMacOS = false;
  static const operatingSystem = 'browser';
  static const operatingSystemVersion = '';
  static const numberOfProcessors = 4;
  static const pathSeparator = '/';
  static const environment = <String, String>{};
}

class Abi {
  static const linuxArm64 = Abi();
  const Abi();
  static Abi current() => const Abi();
  @override
  String toString() => 'browser';
}
