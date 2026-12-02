import 'tile_config.dart';

/// Single configuration file of the Client (Requirements 1.4, 1.5, 20.1, 20.2, 20.4).
///
/// Every value has a fixed default and can be overridden at build time with
/// `--dart-define=NAME=value`. No secrets live here.
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://02hzhng6m8.execute-api.us-east-1.amazonaws.com/prod',
  );

  static const String cognitoPoolId = String.fromEnvironment(
    'COGNITO_POOL_ID',
    defaultValue: 'us-east-1_2qFNA7KQh',
  );

  static const String cognitoClientId = String.fromEnvironment(
    'COGNITO_CLIENT_ID',
    defaultValue: '7tsidvffs8jsj3r5icgqg2ktef',
  );

  static const String region = String.fromEnvironment(
    'AWS_REGION',
    defaultValue: 'us-east-1',
  );

  /// Tile provider API key. It is compiled into `main.dart.js`, so every
  /// browser user can see it. Restrict it at the Tile_Provider (allowed
  /// referrer = CloudFront_Origin, tile product only). Never log it or show
  /// it in the UI.
  static const String tileApiKey = String.fromEnvironment(
    'TILE_API_KEY',
    defaultValue: '',
  );

  static const String fallbackTileUrlLight =
      'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}.png';
  static const String fallbackTileUrlDark =
      'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png';
  static const String fallbackTileAttribution =
      '© OpenStreetMap contributors © CARTO';

  // Empty means "not provided".
  static const String _tileUrlLightDefine = String.fromEnvironment(
    'TILE_URL_LIGHT',
    defaultValue: '',
  );
  static const String _tileUrlDarkDefine = String.fromEnvironment(
    'TILE_URL_DARK',
    defaultValue: '',
  );
  static const String _tileAttributionDefine = String.fromEnvironment(
    'TILE_ATTRIBUTION',
    defaultValue: '',
  );

  /// Resolved tile URL templates used by every map screen.
  static final String tileUrlLight = TileConfig.resolve(
    template: _tileUrlLightDefine,
    apiKey: tileApiKey,
    fallback: fallbackTileUrlLight,
  );

  static final String tileUrlDark = TileConfig.resolve(
    template: _tileUrlDarkDefine,
    apiKey: tileApiKey,
    fallback: fallbackTileUrlDark,
  );

  /// Stays `const`: it is used inside const widgets.
  static const String tileAttribution = _tileAttributionDefine != ''
      ? _tileAttributionDefine
      : fallbackTileAttribution;

  /// `path` (default) or `hash`.
  static const String urlStrategy = String.fromEnvironment(
    'URL_STRATEGY',
    defaultValue: 'path',
  );

  static String get cognitoEndpoint =>
      'https://cognito-idp.$region.amazonaws.com/';
}
