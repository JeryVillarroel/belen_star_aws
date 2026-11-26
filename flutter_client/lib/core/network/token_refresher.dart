/// Supplies and renews the Cognito ID token for the network layer without
/// depending on the concrete session store (Req 4.1, 4.3, 4.4).
abstract class TokenRefresher {
  /// Current Cognito ID token, or null when there is no Session.
  String? get idToken;

  /// True when a refresh token exists.
  bool get canRefresh;

  /// Refreshes the Session through Cognito and returns the new ID token.
  /// Throws when the refresh fails.
  Future<String> refresh();

  /// Called once when the refresh fails: the Session must be cleared.
  void onSessionExpired();
}
