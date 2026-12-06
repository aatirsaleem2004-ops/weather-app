// Platform-selecting export for the database.
//
// Native (Android / iOS / desktop): real SQLite via sqflite_common_ffi
// — see database_helper_io.dart.
// Web: dart:ffi is unavailable on web, so the same public API is backed
// by an in-memory store — see database_helper_web.dart. Data therefore
// persists for the browser session on web, and permanently on native.
// sqflite_common_ffi_web is listed in pubspec for a future switch to a
// persistent web backend; it is not wired in yet, to keep the web build
// reliable in v1.0.0.
export 'database_helper_io.dart'
    if (dart.library.js_interop) 'database_helper_web.dart';
