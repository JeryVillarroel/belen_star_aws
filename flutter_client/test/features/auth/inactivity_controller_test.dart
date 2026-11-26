import 'package:belen_star/features/auth/bloc/inactivity_controller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('warns after 30 min idle and signs out after 2 more min', () {
    fakeAsync((async) {
      var timeouts = 0;
      final c = InactivityController(onTimeout: () => timeouts++)..start();
      async.elapse(const Duration(minutes: 29, seconds: 59));
      expect(c.phase, InactivityPhase.active);
      async.elapse(const Duration(seconds: 1));
      expect(c.phase, InactivityPhase.warning);
      async.elapse(const Duration(minutes: 1, seconds: 59));
      expect(timeouts, 0);
      async.elapse(const Duration(seconds: 1));
      expect(timeouts, 1);
      expect(c.phase, InactivityPhase.idle);
      c.dispose();
    });
  });

  test('activity resets the idle timer; confirm cancels sign-out', () {
    fakeAsync((async) {
      var timeouts = 0;
      final c = InactivityController(onTimeout: () => timeouts++)..start();
      async.elapse(const Duration(minutes: 20));
      c.registerActivity();
      async.elapse(const Duration(minutes: 20));
      expect(c.phase, InactivityPhase.active);
      async.elapse(const Duration(minutes: 10));
      expect(c.phase, InactivityPhase.warning);
      c.registerActivity(); // ignored during warning
      async.elapse(const Duration(minutes: 1));
      c.confirm();
      expect(c.phase, InactivityPhase.active);
      async.elapse(const Duration(minutes: 5));
      expect(timeouts, 0);
      c.stop();
      async.elapse(const Duration(hours: 2));
      expect(timeouts, 0);
      c.dispose();
    });
  });
}
