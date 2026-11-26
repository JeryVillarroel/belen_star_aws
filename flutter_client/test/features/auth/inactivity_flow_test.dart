import 'package:belen_star/features/auth/bloc/inactivity_controller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('defaults are 30 minutes idle and 2 minutes to confirm (17.6)', () {
    final c = InactivityController(onTimeout: () {});
    expect(c.idleTimeout, const Duration(minutes: 30));
    expect(c.confirmTimeout, const Duration(minutes: 2));
    expect(c.phase, InactivityPhase.idle);
    c.dispose();
  });

  test('notifies listeners on each phase change', () {
    fakeAsync((async) {
      final phases = <InactivityPhase>[];
      final c = InactivityController(onTimeout: () {});
      c.addListener(() => phases.add(c.phase));
      c.start();
      async.elapse(const Duration(minutes: 30));
      c.confirm();
      async.elapse(const Duration(minutes: 32));
      expect(phases, [
        InactivityPhase.active,
        InactivityPhase.warning,
        InactivityPhase.active,
        InactivityPhase.warning,
        InactivityPhase.idle,
      ]);
      c.dispose();
    });
  });

  test('stop during the warning cancels the sign-out', () {
    fakeAsync((async) {
      var timeouts = 0;
      final c = InactivityController(onTimeout: () => timeouts++)..start();
      async.elapse(const Duration(minutes: 31));
      expect(c.phase, InactivityPhase.warning);
      c.stop();
      async.elapse(const Duration(hours: 1));
      expect(timeouts, 0);
      expect(c.phase, InactivityPhase.idle);
      c.dispose();
    });
  });

  test('activity and confirm are ignored when not tracking', () {
    fakeAsync((async) {
      var timeouts = 0;
      final c = InactivityController(onTimeout: () => timeouts++);
      c.registerActivity();
      c.confirm();
      async.elapse(const Duration(hours: 2));
      expect(timeouts, 0);
      expect(c.phase, InactivityPhase.idle);
      c.dispose();
    });
  });
}
