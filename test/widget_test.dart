import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:weather_app/main.dart';
import 'package:weather_app/models/weather.dart';
import 'package:weather_app/screens/home_screen.dart';
import 'package:weather_app/services/moon_phase.dart' as moon_phase;
import 'package:weather_app/services/sample_data.dart';
import 'package:weather_app/services/weather_background.dart';
import 'package:weather_app/theme/app_theme.dart';
import 'package:weather_app/widgets/animated_icon.dart';
import 'package:weather_app/widgets/moon_phase_widget.dart';
import 'package:weather_app/widgets/weather_widgets.dart';

/// True when the widget subtree rooted at [root] contains a widget
/// whose runtime type is [type]. Used by the v1.2.38 layering test
/// to find which direct child of the background Stack holds the moon.
bool subtreeHas(Element root, Type type) {
  var found = false;
  void walk(Element e) {
    if (found) return;
    if (e.widget.runtimeType == type) {
      found = true;
      return;
    }
    e.visitChildElements(walk);
  }

  walk(root);
  return found;
}

/// True when the widget subtree rooted at [root] contains the HERO
/// moon (keyed 'hero-moon'). v1.2.56: the SUN card now carries its
/// own 20px moon, so a bare MoonPhase match would also catch the SUN
/// card inside the SafeArea subtree — the v1.2.38 layering test must
/// match the hero moon only.
bool subtreeHasHeroMoon(Element root) {
  var found = false;
  void walk(Element e) {
    if (found) return;
    if (e.widget.key == const ValueKey('hero-moon')) {
      found = true;
      return;
    }
    e.visitChildElements(walk);
  }

  walk(root);
  return found;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('App launches to permission, then shows 18° sample data',
      (tester) async {
    await tester.pumpWidget(const WeatherApp());

    // Permission screen (reference screenshot 1).
    expect(find.text("Allow Weather to access this device's location?"),
        findsOneWidget);
    expect(find.text('While using the app'), findsOneWidget);
    expect(find.text('Only this time'), findsOneWidget);
    expect(find.text("Don't allow"), findsOneWidget);

    // Deny -> Vehari demo data (reference screenshot 2).
    // runAsync: the SQLite open + weather load complete on real async
    // time (native ffi), which fake-time pumps alone do not deliver.
    // pumpAndSettle cannot be used here: the loading spinner animates
    // continuously while the load is in flight.
    await tester.tap(find.text("Don't allow"));
    // Poll in real time until the home screen appears (first SQLite open
    // is slow in the test VM — up to ~6s). See the comment above.
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }

    // v1.2.47: the header is the city name ONLY ("Vehari", no
    // temperature, no heart) with the region line under it.
    expect(find.text('Vehari'), findsOneWidget);
    expect(find.text('Punjab, Pakistan'), findsOneWidget);
    expect(find.text('18°'), findsWidgets);
    // v1.2.52: the hero "°" is static now (the v1.2.25 pulse is gone)
    // — the number and the sign are still separate texts.
    expect(find.text('18'), findsOneWidget);
    expect(find.text('°'), findsOneWidget);
    expect(find.textContaining('Overcast'), findsWidgets);
    // v1.2.47: card headings are uppercase (the sidebar's `.card h2`).
    expect(find.text('NEXT 24 HOURS'), findsOneWidget);
    expect(find.text('NEXT 7 DAYS'), findsOneWidget);
    expect(find.text('LIFE INDEX'), findsOneWidget);
    expect(
      find.text('Demo data — add your WeatherAPI key for live weather'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Hero (v1.2.37): condition icon only; moon floats on the arc with its label',
      (tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);

    // The hero is the condition icon only now (v1.2.37) — the moon
    // left the hero Row and floats on its nightly arc. The hero
    // Column is the nearest Column ancestor of the temperature.
    final heroColumn = find
        .ancestor(of: find.text('18'), matching: find.byType(Column))
        .first;
    expect(
      find.descendant(of: heroColumn, matching: find.byType(MoonPhase)),
      findsNothing,
    );
    final heroIcon = find.descendant(
      of: heroColumn,
      matching: find.byType(WeatherIcon),
    );
    expect(heroIcon, findsOneWidget);
    // v1.2.47: the hero icon is 74px at night, 92px in the day (the
    // sidebar's `.hero .ic`) — the expectation follows the time of
    // the test run, like the moon branch below.
    final iconNight = isNight(
      now: DateTime.now(),
      sunrise: '6:48 AM',
      sunset: '5:10 PM',
    );
    final iconSize = iconNight ? 74.0 : 92.0;
    expect(tester.getSize(heroIcon), Size(iconSize, iconSize));

    // v1.2.39: the three header pill icons are WHITE (user's
    // screenshot): Earth/globe and the settings gear are Lottie
    // icons tinted via AnimatedAppIcon.color; the search icon is a
    // plain Material icon. The bob / press-only gear / globe loop
    // are unchanged — only the colour moved from cyan to white.
    final globeIcon = tester.widget<AnimatedAppIcon>(
      find.descendant(
        of: find.byTooltip('Map'),
        matching: find.byType(AnimatedAppIcon),
      ),
    );
    expect(globeIcon.color, Colors.white);
    final searchIcon = tester.widget<Icon>(
      find.descendant(
        of: find.byTooltip('Search & favourites'),
        matching: find.byType(Icon),
      ),
    );
    expect(searchIcon.icon, Icons.search);
    expect(searchIcon.color, Colors.white);
    final gearIcon = tester.widget<AnimatedAppIcon>(
      find.descendant(
        of: find.byTooltip('Settings'),
        matching: find.byType(AnimatedAppIcon),
      ),
    );
    expect(gearIcon.color, Colors.white);

    // v1.2.38: the cloud icon must never move, moon or no moon. Its
    // rect is identical whether the floating moon is on its arc or
    // hidden (measured at the 800x600 test viewport with the demo
    // chip showing) — the moon is a Positioned overlay in the
    // background layer, so it cannot affect the hero's layout.
    // This assertion runs in both branches below (night and day).
    // v1.2.47: the hero sits 11px higher than before (scroll top 18,
    // header without the 48px heart button, gap 26) — measured top
    // 169; the icon is centred on 400 and its size follows
    // day/night (74 / 92), so the rect is built from iconSize.
    expect(
      tester.getRect(heroIcon),
      Rect.fromLTWH(400 - iconSize / 2, 169, iconSize, iconSize),
    );

    // The floating moon: present only at night while the moon is up.
    // Derive the expectation from the same pure helpers the app
    // uses (demo: sunrise 6:48 AM, sunset 5:10 PM, moonrise
    // 5:00 PM, moonset 7:00 AM). The test viewport is 800px wide.
    // Tolerance 2px: the app's build-time now and the test's now can
    // differ by seconds, and the moon moves <1px per minute.
    final now = DateTime.now();
    final progress = moon_phase.moonProgress(
      now: now,
      moonrise: '5:00 PM',
      moonset: '7:00 AM',
    );
    final night = isNight(now: now, sunrise: '6:48 AM', sunset: '5:10 PM');
    if (progress != null && night) {
      expect(find.byKey(const ValueKey('hero-moon')), findsOneWidget);
      final pos = moon_phase.moonArcPosition(
        progress: progress,
        width: 800,
        moonSize: 84,
      );
      final moonRect =
          tester.getRect(find.byKey(const ValueKey('hero-moon')));
      expect(moonRect.left, closeTo(pos.left, 2));
      expect(moonRect.top, closeTo(pos.top, 2));
      // closeTo, not ==: getRect computes height as bottom - top from
      // a fractional top, so it can be 84.00000000000001.
      expect(moonRect.width, closeTo(84, 0.01));
      expect(moonRect.height, closeTo(84, 0.01));
      // v1.2.39: the phase label travels with the moon, now 10px
      // ABOVE it, centred over it.
      // v1.2.48: the label is clamped to the screen edges — near the
      // arc ends it shifts inwards instead of clipping, so its
      // centre is the moon's centre clamped to [118, 682] at the
      // 800px test viewport (220px label, 8px margins).
      expect(find.text('Last Quarter · 45% lit'), findsOneWidget);
      final labelRect =
          tester.getRect(find.text('Last Quarter · 45% lit'));
      // v1.2.60: the label lifts clear of the header region line
      // when the low moon would put it on top of the region text,
      // so the gap is 10px normally and larger when lifted. Derive
      // its expected position from the same pure helper the app
      // uses (paddingTop 0 in tests: no SafeArea inset), so this
      // test no longer depends on the time of day it runs.
      expect(
        labelRect.bottom,
        closeTo(
          moon_phase.moonLabelTop(moonTop: pos.top, paddingTop: 0) + 15,
          2,
        ),
      );
      expect(
        labelRect.center.dx,
        closeTo(moonRect.center.dx.clamp(118.0, 682.0), 1),
      );
      // And it never leaves the screen at all.
      expect(labelRect.left, greaterThanOrEqualTo(0));
      expect(labelRect.right, lessThanOrEqualTo(800));

      // v1.2.38 layering: the moon must paint BEHIND the hero
      // content. In the background Stack, the moon overlay must come
      // before the SafeArea subtree that holds the hero — Stack
      // paints children in order, so the moon can never cover the
      // cloud icon or push it out of its position.
      final moonElement =
          tester.element(find.byKey(const ValueKey('hero-moon')));
      Element? bgStack;
      moonElement.visitAncestorElements((ancestor) {
        if (ancestor.widget is Stack) {
          var hasSafeArea = false;
          ancestor.visitChildElements((child) {
            if (child.widget is SafeArea) hasSafeArea = true;
          });
          if (hasSafeArea) {
            bgStack = ancestor;
            return false; // nearest match found — stop.
          }
        }
        return true;
      });
      expect(bgStack != null, isTrue);
      var moonIndex = -1;
      var heroIndex = -1;
      var childIndex = 0;
      bgStack!.visitChildElements((child) {
        if (subtreeHasHeroMoon(child)) moonIndex = childIndex;
        if (child.widget is SafeArea) heroIndex = childIndex;
        childIndex++;
      });
      expect(moonIndex, greaterThanOrEqualTo(0));
      expect(heroIndex, greaterThan(moonIndex));
    } else {
      // Daytime, or before moonrise / after moonset: no moon, no
      // label anywhere on the screen.
      expect(find.byType(MoonPhase), findsNothing);
      expect(find.text('Last Quarter · 45% lit'), findsNothing);
    }
  });

  testWidgets(
      'v1.2.48: Plus Jakarta Sans is the app font; AQI shows the full quality text',
      (tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);

    // Font: the theme declares Plus Jakarta Sans (the screenshot
    // app's font) and the ambient default text style carries it, so
    // every screen renders in it — the app had NO font before and
    // fell back to Flutter's default. (ThemeData has no fontFamily
    // getter; the family lands in the text theme.)
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.theme?.textTheme.bodyMedium?.fontFamily,
      'Plus Jakarta Sans',
    );
    final defaultStyle =
        DefaultTextStyle.of(tester.element(find.text('Vehari')));
    expect(defaultStyle.style.fontFamily, 'Plus Jakarta Sans');

    // AQI: the full "Heavy pollution" — the demo suffix was the
    // truncated literal 'Heavy poll…'. The separator + label are
    // joined with non-breaking spaces (the sidebar's .tail), so the
    // plain text carries \u00A0 inside the tail; normalise it before
    // asserting.
    final aqiRich = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('AQI'),
      ),
    );
    final plain = aqiRich.text.toPlainText().replaceAll('\u00A0', ' ');
    expect(plain, contains('231 AQI'));
    expect(plain, contains('Heavy pollution'));
    expect(plain, isNot(contains('…')));
  });

  test('Demo data has a 7-day forecast (v1.2.50)', () {
    final demo = SampleData.vehari(now: DateTime(2026, 12, 4, 7, 55));
    expect(demo.daily.length, 7);
    expect(demo.daily[0].maxTempC, 26.0);
    expect(demo.daily[2].maxTempC, 25.0);
    expect(demo.daily[6].minTempC, 13.0);
    expect(demo.daily[6].maxTempC, 23.0);
    expect(demo.daily[6].conditionText, 'Cloudy');
    // Dates are relative to today: Today + the next 6 days.
    expect(demo.daily[0].date, DateTime(2026, 12, 4));
    expect(demo.daily[6].date, DateTime(2026, 12, 10));
  });

  testWidgets(
      'Hourly strip (v1.2.50): "Now" hour has the sidebar pill highlight, other hours do not',
      (tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('Vehari'), findsOneWidget);

    // The "Now" item (first hour) carries the sidebar `.hour.now`
    // pill: cyan-tinted gradient, 1px cyan border, radius 16.
    final nowItem = tester.widget<Container>(
      find.byKey(const ValueKey('hourly-item-0')),
    );
    final decoration = nowItem.decoration as BoxDecoration?;
    expect(decoration, isNotNull);
    expect(decoration!.borderRadius, BorderRadius.circular(16));
    expect(decoration.border, isNotNull);
    final gradient = decoration.gradient as LinearGradient?;
    expect(gradient, isNotNull);
    expect(
      gradient!.colors,
      [
        const Color(0xFF38E1FF).withValues(alpha: 0.34),
        Colors.white.withValues(alpha: 0.12),
      ],
    );
    // The following hours stay plain — no decoration at all.
    for (var i = 1; i < 4; i++) {
      final item = tester.widget<Container>(
        find.byKey(ValueKey('hourly-item-$i')),
      );
      expect(item.decoration, isNull);
    }
  });

  testWidgets(
      'Daily card (v1.2.50): More expands the 7-day list',
      (tester) async {
    await tester.pumpWidget(const WeatherApp());
    await tester.tap(find.text("Don't allow"));
    for (var i = 0;
        i < 10 && find.text('Vehari').evaluate().isEmpty;
        i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(seconds: 1));
      });
      await tester.pump();
    }
    expect(find.text('NEXT 7 DAYS'), findsOneWidget);
    // Collapsed: first 5 days only — day 7 (13° / 23°) is hidden.
    expect(find.text('13° / 23°'), findsNothing);
    // The daily card's More is a TextButton; the bottom "More" row
    // below Life Index is a ListTile, so scope to the TextButton.
    await tester.ensureVisible(find.widgetWithText(TextButton, 'More'));
    await tester.tap(find.widgetWithText(TextButton, 'More'));
    await tester.pump();
    // Expanded: the full 7-day list, day 7 included.
    expect(find.text('13° / 23°'), findsOneWidget);
    expect(find.text('Less'), findsOneWidget);
  });

  testWidgets(
      'Daily card (v1.2.50): a 3-day response renders exactly 3 rows, no crash',
      (tester) async {
    // A post-trial Free-plan response returns 3 days: the card must
    // render exactly those 3, without crashing and without demo data.
    final demo = SampleData.vehari(now: DateTime(2026, 12, 4, 7, 55));
    final threeDay = _withDaily(demo, demo.daily.take(3).toList());
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(
        weather: threeDay,
        isDemo: false,
        fromCache: false,
        isLoading: false,
        error: null,
        unit: 'C',
        isFavorite: false,
        onRefresh: () {},
        onOpenSearch: () {},
        onOpenSettings: () {},
        onToggleFavorite: () {},
        onOpenMap: () {},
      ),
    ));
    await tester.pump();
    expect(find.text('NEXT 7 DAYS'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('13° / 25°'), findsOneWidget); // day 3
    expect(find.text('13° / 23°'), findsNothing); // day 7 not returned
    // More expands but there is nothing more to show — still 3 rows.
    await tester.ensureVisible(find.widgetWithText(TextButton, 'More'));
    await tester.tap(find.widgetWithText(TextButton, 'More'));
    await tester.pump();
    expect(find.text('13° / 23°'), findsNothing);
    expect(find.text('13° / 25°'), findsOneWidget);
  });

  group('More details dialog + static degree sign (v1.2.52)', () {
    Future<void> pumpHome(WidgetTester tester) async {
      final demo = SampleData.vehari(now: DateTime(2026, 12, 4, 8, 0));
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            weather: demo,
            isDemo: true,
            fromCache: false,
            isLoading: false,
            error: null,
            unit: 'C',
            isFavorite: false,
            onRefresh: () {},
            onOpenSearch: () {},
            onOpenSettings: () {},
            onToggleFavorite: () {},
            onOpenMap: () {},
          ),
        ),
      );
      await tester.pump();
    }

    Finder dialogIcon(String asset) => find.descendant(
      of: find.byType(Dialog),
      matching: find.byWidgetPredicate(
        (w) => w is AnimatedAppIcon && w.asset == asset,
      ),
    );

    testWidgets('dialog is a glass card with 6 cyan animated icons',
        (tester) async {
      await pumpHome(tester);
      await tester.ensureVisible(find.widgetWithText(ListTile, 'More'));
      await tester.tap(find.widgetWithText(ListTile, 'More'));
      await tester.pump();
      expect(find.text('More details'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      // GlassCard language, not the old flat AlertDialog.
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(GlassCard),
        ),
        findsOneWidget,
      );
      // One animated icon per row, all cyan (the old dialog used
      // Colors.black54 icons on a dark background — invisible).
      // Pressure uses activity.json: the catalog has no gauge icon.
      for (final asset in [
        'assets/animations/thermometer.json',
        'assets/animations/visibility.json',
        'assets/animations/activity.json',
        'assets/animations/cloud.json',
        'assets/animations/wind.json',
        'assets/animations/map-pin.json',
      ]) {
        final iconFinder = dialogIcon(asset);
        expect(iconFinder, findsOneWidget, reason: asset);
        expect(
          tester.widget<AnimatedAppIcon>(iconFinder).color,
          AuroraColors.cyan,
          reason: asset,
        );
      }
      expect(find.text('Feels like: 18°'), findsOneWidget);
      expect(find.text('Pressure: 1015 mb'), findsOneWidget);
      // Close dismisses the dialog.
      await tester.tap(find.text('Close'));
      await tester.pump();
      expect(find.text('More details'), findsNothing);
    });

    testWidgets('hero degree sign is static — no scale animation',
        (tester) async {
      await tester.pumpWidget(const WeatherApp());
      await tester.tap(find.text("Don't allow"));
      for (var i = 0;
          i < 10 && find.text('Vehari').evaluate().isEmpty;
          i++) {
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(seconds: 1));
        });
        await tester.pump();
      }
      expect(find.text('°'), findsOneWidget);
      // The old v1.2.25 pulse wrapped the sign in a Transform.scale
      // cycling 1 → 1.25 → 1 over 1.8 s. The static sign must never
      // scale: every Transform above it (the scroll view's overscroll
      // stretch effect is the only one left) stays at scale 1.0, now
      // and across a full old pulse cycle.
      bool degreeTransformsAreIdentity() {
        final transforms = find.ancestor(
          of: find.text('°'),
          matching: find.byType(Transform),
        );
        for (final element in transforms.evaluate()) {
          final matrix = (element.widget as Transform).transform;
          if ((matrix.storage[0] - 1.0).abs() > 0.001) return false;
        }
        return true;
      }

      expect(degreeTransformsAreIdentity(), isTrue);
      await tester.pump(const Duration(milliseconds: 900));
      expect(degreeTransformsAreIdentity(), isTrue);
      await tester.pump(const Duration(milliseconds: 900));
      expect(degreeTransformsAreIdentity(), isTrue);
    });
  });
}

/// Same weather with a different daily list (WeatherData has no
/// copyWith) — used to simulate a short API response.
WeatherData _withDaily(WeatherData w, List<DailyForecast> daily) {
  return WeatherData(
    locationName: w.locationName,
    region: w.region,
    country: w.country,
    lat: w.lat,
    lon: w.lon,
    tempC: w.tempC,
    feelsLikeC: w.feelsLikeC,
    conditionText: w.conditionText,
    conditionIcon: w.conditionIcon,
    humidity: w.humidity,
    windKph: w.windKph,
    windDir: w.windDir,
    uv: w.uv,
    visKm: w.visKm,
    pressureMb: w.pressureMb,
    cloud: w.cloud,
    precipMm: w.precipMm,
    aqiUsEpaIndex: w.aqiUsEpaIndex,
    sunrise: w.sunrise,
    sunset: w.sunset,
    moonrise: w.moonrise,
    moonset: w.moonset,
    moonPhase: w.moonPhase,
    moonIllumination: w.moonIllumination,
    hourly: w.hourly,
    daily: daily,
    lastUpdated: w.lastUpdated,
  );
}
