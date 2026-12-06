import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/main.dart';
import 'package:weather_app/services/sample_data.dart';

/// v1.2.57: Home re-fetches the weather every 15 minutes on its own,
/// so the hero "Updated HH:MM" time moves without a pull-to-refresh.
/// The interval is a constructor parameter of [WeatherApp] so these
/// tests can pass a short one.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('shouldAutoRefresh guard: only a mounted, loaded, idle app reloads',
      () {
    final weather = SampleData.vehari();
    expect(
      shouldAutoRefresh(mounted: true, weather: weather, loading: false),
      isTrue,
    );
    // Permission screen (nothing loaded yet): never refresh.
    expect(
      shouldAutoRefresh(mounted: true, weather: null, loading: false),
      isFalse,
    );
    // A load already in flight: never start a second one.
    expect(
      shouldAutoRefresh(mounted: true, weather: weather, loading: true),
      isFalse,
    );
    // Disposed: never touch state.
    expect(
      shouldAutoRefresh(mounted: false, weather: weather, loading: false),
      isFalse,
    );
  });

  testWidgets('auto-refresh reloads on timer ticks, "Updated" moves',
      (tester) async {
    await tester.pumpWidget(
      const WeatherApp(refreshInterval: Duration(milliseconds: 100)),
    );
    await tester.tap(find.text("Don't allow"));
    // Poll in real time until Home appears — the first SQLite open
    // and the weather load complete on real async time (native ffi),
    // which fake-time pumps alone do not deliver (same pattern as
    // widget_test.dart).
    for (var i = 0; i < 10 && find.text('Vehari').evaluate().isEmpty; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);
    final before = _updatedText(tester);

    // The demo "Updated" label has minute precision, and
    // DateTime.now() is REAL time in widget tests (the fake clock
    // only drives Timers) — so wait in real time until just past the
    // next minute boundary, then let a tick reload.
    final now = DateTime.now();
    final wait = Duration(seconds: 62 - now.second);
    await tester.runAsync(() async {
      await Future<void>.delayed(wait);
    });
    await tester.pump(const Duration(milliseconds: 300));
    // The reload's SQLite read completes on real time, not fake
    // time — poll until the "Updated" time moves.
    for (var i = 0; i < 10 && _updatedText(tester) == before; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(_updatedText(tester), isNot(before));
  });

  testWidgets('no reload while the permission screen is showing',
      (tester) async {
    await tester.pumpWidget(
      const WeatherApp(refreshInterval: Duration(milliseconds: 100)),
    );
    expect(find.text("Don't allow"), findsOneWidget);
    // Five ticks on the permission screen: the screen must stay put
    // and no Home content may appear. (The guard itself — weather
    // null means no reload — is covered by the unit test above; this
    // asserts the ticks disturb nothing on screen.)
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text("Don't allow"), findsOneWidget);
    expect(find.text('Vehari'), findsNothing);
  });

  testWidgets('disposing the app cancels the timer', (tester) async {
    await tester.pumpWidget(
      const WeatherApp(refreshInterval: Duration(minutes: 1)),
    );
    await tester.tap(find.text("Don't allow"));
    for (var i = 0; i < 10 && find.text('Vehari').evaluate().isEmpty; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);
    // Dispose the app, then advance far past the interval: a timer
    // that was not cancelled would fire into a disposed state.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 10));
    await tester.pump();
    // No exception — the timer was cancelled on dispose (and the
    // tick also checks mounted, so a stray tick could not setState).
  });
}

/// The hero feels line: "Feels like 17° · Updated 7:45 PM".
String _updatedText(WidgetTester tester) {
  final text = tester.widget<Text>(find.textContaining('Updated '));
  return text.data ?? '';
}
