/// What only a browser can answer. Everywhere else nothing here applies.
library;

export 'browser_none.dart' if (dart.library.js_interop) 'browser_web.dart';
