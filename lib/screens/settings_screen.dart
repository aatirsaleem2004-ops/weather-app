import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config.dart';
import '../services/weather_background.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_icon.dart';
import '../widgets/weather_background_view.dart';

/// Settings — exactly the reference screenshot 5 layout, but with the
/// app's real version (1.1.0). Toggles and the temperature unit are
/// persisted to the SQLite settings table via the callbacks from main.
///
/// v1.2.45: the page shows the SAME background as Home — the current
/// dynamic Pexels photo Home computed (passed in as [background]),
/// with the same Ken Burns zoom and the same scrim, so the glass
/// cards stay readable. The AppBar is transparent and the body
/// extends behind it, so the photo covers the whole screen like Home.
/// Cards, text, toggles and behaviour are exactly as before.
class SettingsScreen extends StatefulWidget {
  final String temperatureUnit; // 'celsius' | 'fahrenheit'
  final bool updateWithMobileData;
  final bool soundEffects;
  final ValueChanged<String> onTemperatureUnitChanged;
  final ValueChanged<bool> onMobileDataChanged;
  final ValueChanged<bool> onSoundEffectsChanged;

  /// Home's current background (the `backgroundFor` result Home
  /// computed for its own photo). Null when Home had no weather yet
  /// — the page then falls back to the plain Aurora gradient, exactly
  /// like Home's null case.
  final WeatherBackground? background;

  const SettingsScreen({
    super.key,
    required this.temperatureUnit,
    required this.updateWithMobileData,
    required this.soundEffects,
    required this.onTemperatureUnitChanged,
    required this.onMobileDataChanged,
    required this.onSoundEffectsChanged,
    this.background,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // v1.2.45: back-icon key + pending guard (Map back pattern, v1.2.42
  // / Search back, v1.2.43).
  final _backIconKey = GlobalKey<AnimatedAppIconState>();
  bool _backPending = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: WeatherBackgroundView(
        background: widget.background,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // v1.2.51: custom header row (was an AppBar) — the
              // sidebar's `.set-head`: a 44px back circle
              // (#1b1f3a with a #5b2a86 border) + the 23px title,
              // gap 16. The header sits at 20px from the edge
              // (the view's 16px pad + the set-head's 4px) and
              // 26px from the top (pad 8 + set-head 18). An
              // AppBar's 56px toolbar could never match the
              // sidebar's 72px header — and worse, the old
              // `extendBodyBehindAppBar` body started under the
              // AppBar, so the first card overlapped the title
              // row by ~36px. The header is fixed above the
              // scrolling content, like the AppBar was.
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AuroraColors.darkCard,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: AuroraColors.violetBorder,
                            ),
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: IconButton(
                              tooltip: 'Back',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(
                                width: 44,
                                height: 44,
                              ),
                              icon: AnimatedAppIcon(
                                key: _backIconKey,
                                asset: 'assets/animations/arrow-left.json',
                                size: 28,
                                color: Colors.white,
                                repeat: false,
                                autoStart: false,
                              ),
                              onPressed: () {
                                if (_backPending) return;
                                final state = _backIconKey.currentState;
                                if (state != null && state.isLoaded) {
                                  _backPending = true;
                                  state.playOnce();
                                  // Capture the navigator before the
                                  // async gap
                                  // (use_build_context_synchronously).
                                  final navigator = Navigator.of(context);
                                  Future.delayed(
                                    const Duration(milliseconds: 350),
                                    () {
                                      if (!mounted) return;
                                      _backPending = false;
                                      navigator.pop();
                                    },
                                  );
                                } else {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Text(
                      // v1.2.47: 23px weight 800, letter-spacing -0.3
                      // — the sidebar's `.set-head h1`.
                      'Settings',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  // v1.2.47: 16px sides, 40px bottom (was 20 all round) —
                  // the sidebar's `.pad`. v1.2.51: top 16 (was 20) — the
                  // first card's own 16px top margin.
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Card(
                        child: Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              horizontalTitleGap: 12,
                              // v1.2.47: leading animated icon, 22px cyan
                              // (the sidebar's `.set-row .ua-icon`) — the
                              // Flutter rows had none at all.
                              leading: const AnimatedAppIcon(
                                asset: 'assets/animations/thermometer.json',
                                size: 22,
                                color: AuroraColors.cyan,
                                repeat: false,
                              ),
                              title: const Text(
                                'Temperature Unit',
                                style: TextStyle(
                                  color: Colors.white,
                                  // v1.2.47: 16.5px weight 600 (was 18) —
                                  // the sidebar's `.s-title`.
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                widget.temperatureUnit == 'fahrenheit'
                                    ? 'Fahrenheit °F'
                                    : 'Celsius °C',
                                style: TextStyle(
                                  // v1.2.47: 14px white 0.6 (was 15 white54)
                                  // — the sidebar's `.s-sub`.
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 14,
                                ),
                              ),
                              // v1.2.45: animated chevron-right (was the
                              // static chevron_right) — cyan, plays once on
                              // appear at half speed like the other small
                              // action icons.
                              // v1.2.47: 17px (was 24) — the sidebar's
                              // `.chev svg`.
                              trailing: const AnimatedAppIcon(
                                asset: 'assets/animations/chevron-right.json',
                                size: 17,
                                color: Color(0x73FFFFFF),
                                repeat: false,
                              ),
                              onTap: () => _pickUnit(context),
                            ),
                            const Divider(color: Color(0x1FFFFFFF), height: 1),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              // v1.2.47: leading smartphone icon (see above).
                              secondary: const AnimatedAppIcon(
                                asset: 'assets/animations/smartphone.json',
                                size: 22,
                                color: AuroraColors.cyan,
                                repeat: false,
                              ),
                              title: const Text(
                                'Update with Mobile Data',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              value: widget.updateWithMobileData,
                              // v1.2.51: the sidebar's `.switch` — a WHITE
                              // 26px knob on a solid cyan track when on
                              // (#38e1ff, cyan 0.55 outline), white 0.22
                              // track with a white 0.18 outline when off.
                              // (Was a cyan thumb on a translucent cyan
                              // track — the screenshot's knobs are white.)
                              activeThumbColor: Colors.white,
                              activeTrackColor: AuroraColors.cyan,
                              inactiveThumbColor: Colors.white,
                              inactiveTrackColor: Colors.white.withValues(
                                alpha: 0.22,
                              ),
                              trackOutlineColor:
                                  WidgetStateProperty.resolveWith((states) {
                                    if (states.contains(WidgetState.selected)) {
                                      return AuroraColors.cyan.withValues(
                                        alpha: 0.55,
                                      );
                                    }
                                    return Colors.white.withValues(alpha: 0.18);
                                  }),
                              onChanged: widget.onMobileDataChanged,
                            ),
                            const Divider(color: Color(0x1FFFFFFF), height: 1),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              // v1.2.47: leading volume icon (see above).
                              secondary: const AnimatedAppIcon(
                                asset: 'assets/animations/volume.json',
                                size: 22,
                                color: AuroraColors.cyan,
                                repeat: false,
                              ),
                              title: const Text(
                                'Weather Background Sound Effects',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              value: widget.soundEffects,
                              // v1.2.51: white knob + solid cyan track (see
                              // the Mobile Data switch above).
                              activeThumbColor: Colors.white,
                              activeTrackColor: AuroraColors.cyan,
                              inactiveThumbColor: Colors.white,
                              inactiveTrackColor: Colors.white.withValues(
                                alpha: 0.22,
                              ),
                              trackOutlineColor:
                                  WidgetStateProperty.resolveWith((states) {
                                    if (states.contains(WidgetState.selected)) {
                                      return AuroraColors.cyan.withValues(
                                        alpha: 0.55,
                                      );
                                    }
                                    return Colors.white.withValues(alpha: 0.18);
                                  }),
                              onChanged: widget.onSoundEffectsChanged,
                            ),
                          ],
                        ),
                      ),
                      // v1.2.47: card gaps are 16 (was 20) — the sidebar's
                      // `.set-card` margin-top.
                      const SizedBox(height: 16),
                      _Card(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          horizontalTitleGap: 12,
                          // v1.2.47: leading alert-circle icon (see above).
                          leading: const AnimatedAppIcon(
                            asset: 'assets/animations/alert-circle.json',
                            size: 22,
                            color: AuroraColors.cyan,
                            repeat: false,
                          ),
                          title: const Text(
                            'Report an Issue',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          // v1.2.45: animated chevron-right (was static).
                          trailing: const AnimatedAppIcon(
                            asset: 'assets/animations/chevron-right.json',
                            size: 17,
                            color: Color(0x73FFFFFF),
                            repeat: false,
                          ),
                          onTap: () => _showInfoDialog(
                            context,
                            'Report an Issue',
                            'To report an issue, email the developer from your mail app '
                                'with the app version (${Config.appVersion}) and a short '
                                'description of what went wrong. No report is sent '
                                'automatically from this screen.',
                          ),
                        ),
                      ),
                      // v1.2.47: the About label sits 26px under the card
                      // (was 24) — the sidebar's `.set-label` margin.
                      const SizedBox(height: 26),
                      Padding(
                        // v1.2.47: 6px left, no bottom padding (was 8 / 8).
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          // v1.2.47: "ABOUT", 13px weight 700,
                          // letter-spacing 0.8, cyan 0.8 (was "About", 16px
                          // white54) — the sidebar's `.set-label`.
                          'ABOUT',
                          style: TextStyle(
                            color: AuroraColors.cyan.withValues(alpha: 0.8),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      _Card(
                        child: Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              horizontalTitleGap: 12,
                              // v1.2.47: leading file-text icon (see above).
                              leading: const AnimatedAppIcon(
                                asset: 'assets/animations/file-text.json',
                                size: 22,
                                color: AuroraColors.cyan,
                                repeat: false,
                              ),
                              title: const Text(
                                'User Agreement',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              // v1.2.45: animated chevron-right (was static).
                              trailing: const AnimatedAppIcon(
                                asset: 'assets/animations/chevron-right.json',
                                size: 17,
                                color: Color(0x73FFFFFF),
                                repeat: false,
                              ),
                              onTap: () => _showInfoDialog(
                                context,
                                'User Agreement',
                                'This weather app shows current and forecast weather '
                                    'from WeatherAPI.com. Weather data is provided as-is '
                                    'and may differ from actual conditions. Location is '
                                    'used only to fetch weather for your current place, '
                                    'and favourite / recent locations are stored only on '
                                    'your device.',
                              ),
                            ),
                            const Divider(color: Color(0x1FFFFFFF), height: 1),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              horizontalTitleGap: 12,
                              // v1.2.47: leading lock icon (see above).
                              leading: const AnimatedAppIcon(
                                asset: 'assets/animations/lock.json',
                                size: 22,
                                color: AuroraColors.cyan,
                                repeat: false,
                              ),
                              title: const Text(
                                'Privacy Policy',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              // v1.2.45: animated chevron-right (was static).
                              trailing: const AnimatedAppIcon(
                                asset: 'assets/animations/chevron-right.json',
                                size: 17,
                                color: Color(0x73FFFFFF),
                                repeat: false,
                              ),
                              onTap: () => _showInfoDialog(
                                context,
                                'Privacy Policy',
                                'Your location is sent to WeatherAPI.com only to fetch '
                                    'weather. Favourites, recent searches, settings and '
                                    'cached weather are stored in a local SQLite database '
                                    'on your device and are never uploaded. No account or '
                                    'personal data is collected by this app.',
                              ),
                            ),
                            const Divider(color: Color(0x1FFFFFFF), height: 1),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              horizontalTitleGap: 12,
                              // v1.2.47: the Version row has no leading icon
                              // (the sidebar's version row has none either).
                              title: const Text(
                                'Version',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                Config.appVersion,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.6),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickUnit(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Temperature Unit'),
        content: RadioGroup<String>(
          groupValue: widget.temperatureUnit,
          onChanged: (v) {
            if (v != null) widget.onTemperatureUnitChanged(v);
            Navigator.of(context).pop();
          },
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String>(
                title: Text('Celsius °C'),
                value: 'celsius',
              ),
              RadioListTile<String>(
                title: Text('Fahrenheit °F'),
                value: 'fahrenheit',
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfoDialog(BuildContext context, String title, String body) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      // v1.2.47: 4px vertical padding (was 6), full-opacity violet
      // border (was 0.5 alpha) — the sidebar's `.set-card`.
      // v1.2.51: the sidebar's 0 10px 30px black 0.3 shadow.
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      decoration: BoxDecoration(
        color: AuroraColors.darkCard,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AuroraColors.violetBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            offset: const Offset(0, 10),
            blurRadius: 30,
          ),
        ],
      ),
      child: child,
    );
  }
}
