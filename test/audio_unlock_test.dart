import 'package:flutter_test/flutter_test.dart';
import 'package:weather_app/main.dart';

/// First-interaction audio unlock (v1.2.53, lib/main.dart).
///
/// Chrome blocks `HTMLAudioElement.play()` until the user has tapped
/// the page, so the Home 7-second preview — fired on arrival, before
/// any tap — is silently swallowed. The app's `Listener` calls
/// `AudioUnlock.tryUnlock` on the first pointer-down, which replays
/// the preview for the screen showing. These are pure unit tests of
/// the once-only logic: no player, no widget tree, no platform
/// channel — the action is a plain callback.
void main() {
  group('AudioUnlock (v1.2.53)', () {
    test('first call with sound on runs the action and returns true',
        () {
      final unlock = AudioUnlock();
      var ran = 0;
      expect(
        unlock.tryUnlock(soundEnabled: true, action: () => ran++),
        isTrue,
      );
      expect(ran, 1);
      expect(unlock.used, isTrue);
    });

    test('second call does not run the action again', () {
      final unlock = AudioUnlock();
      var ran = 0;
      unlock.tryUnlock(soundEnabled: true, action: () => ran++);
      expect(
        unlock.tryUnlock(soundEnabled: true, action: () => ran++),
        isFalse,
      );
      expect(ran, 1);
    });

    test('a sound-off tap does not run the action and does not '
        'consume the unlock', () {
      final unlock = AudioUnlock();
      var ran = 0;
      // Sound off at tap time: nothing happens, flag stays clear.
      expect(
        unlock.tryUnlock(soundEnabled: false, action: () => ran++),
        isFalse,
      );
      expect(ran, 0);
      expect(unlock.used, isFalse);
      // The user turns sound on and taps again: the unlock still
      // fires — the earlier sound-off tap must not have consumed it.
      expect(
        unlock.tryUnlock(soundEnabled: true, action: () => ran++),
        isTrue,
      );
      expect(ran, 1);
      expect(unlock.used, isTrue);
    });

    test('a sound-off tap after a successful unlock stays silent', () {
      final unlock = AudioUnlock();
      var ran = 0;
      unlock.tryUnlock(soundEnabled: true, action: () => ran++);
      expect(
        unlock.tryUnlock(soundEnabled: false, action: () => ran++),
        isFalse,
      );
      expect(ran, 1);
    });
  });
}
