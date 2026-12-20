/// Настройки сборки из `--dart-define`.
final class AppConfig {
  const AppConfig({required this.apiUrl, required this.appToken});

  factory AppConfig.fromEnvironment() {
    const url = String.fromEnvironment(
      'API_URL',
      defaultValue: 'http://localhost:8080',
    );
    const token = String.fromEnvironment('APP_TOKEN', defaultValue: 'dev');
    return AppConfig(apiUrl: Uri.parse(url), appToken: token);
  }

  /// Адрес Go-сервера. С iPhone — IP компьютера в локальной сети,
  /// `localhost` там указывает на сам телефон.
  final Uri apiUrl;

  /// Общий Bearer-токен (`APP_TOKEN` сервера). В веб-сборке виден любому.
  final String appToken;
}
