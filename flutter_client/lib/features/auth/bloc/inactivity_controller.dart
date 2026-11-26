import 'dart:async';

import 'package:flutter/foundation.dart';

/// Phases of the inactivity timer.
enum InactivityPhase { idle, active, warning }

/// Inactivity timer for authenticated sessions (Req 17.6, 18.7).
///
/// After [idleTimeout] without [registerActivity] it moves to
/// [InactivityPhase.warning]; if [confirm] is not called within
/// [confirmTimeout], [onTimeout] runs (the caller signs out).
/// Uses [Timer], so it works under `fake_async`.
class InactivityController extends ChangeNotifier {
  InactivityController({
    required this.onTimeout,
    this.idleTimeout = const Duration(minutes: 30),
    this.confirmTimeout = const Duration(minutes: 2),
  });

  final VoidCallback onTimeout;
  final Duration idleTimeout;
  final Duration confirmTimeout;

  Timer? _timer;
  InactivityPhase _phase = InactivityPhase.idle;

  InactivityPhase get phase => _phase;

  /// Begins tracking (user became authenticated).
  void start() {
    _setPhase(InactivityPhase.active);
    _arm(idleTimeout, _onIdle);
  }

  /// Stops tracking (user signed out).
  void stop() {
    _timer?.cancel();
    _timer = null;
    _setPhase(InactivityPhase.idle);
  }

  /// Pointer or keyboard input. Ignored while the confirm dialog is up.
  void registerActivity() {
    if (_phase != InactivityPhase.active) return;
    _arm(idleTimeout, _onIdle);
  }

  /// The user answered the "still there?" dialog.
  void confirm() {
    if (_phase != InactivityPhase.warning) return;
    start();
  }

  void _arm(Duration d, VoidCallback cb) {
    _timer?.cancel();
    _timer = Timer(d, cb);
  }

  void _onIdle() {
    _setPhase(InactivityPhase.warning);
    _arm(confirmTimeout, _onConfirmExpired);
  }

  void _onConfirmExpired() {
    _timer = null;
    _setPhase(InactivityPhase.idle);
    onTimeout();
  }

  void _setPhase(InactivityPhase p) {
    if (_phase == p) return;
    _phase = p;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
