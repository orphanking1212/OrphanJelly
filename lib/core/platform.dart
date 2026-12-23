/// `dart:io` and [Abi] for every build. Browsers have neither, so there a
/// stand-in answers "none of these systems".
library;

export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';
