class AppConfig {
  AppConfig._();

  static const String appName = 'GoaSplit';
  static const String appScheme = 'goasplit';
  static const String defaultCurrency = 'INR';
  static const String defaultTimezone = 'Asia/Kolkata';

  static const String apiOrigin = String.fromEnvironment(
    'API_ORIGIN',
    defaultValue: 'http://10.0.2.2:8000',
  );

  static String get apiBaseUrl => '$apiOrigin/api/v1';

  static const Duration requestTimeout = Duration(seconds: 20);
  static const Duration uploadTimeout = Duration(seconds: 60);

  static const int maxReceiptMb = 10;
  static const int maxAvatarMb = 4;

  static const String defaultMapStyleUrl =
      'https://tiles.openfreemap.org/styles/liberty';
  static const String osmRasterTileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
}
