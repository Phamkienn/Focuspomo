/// Build information injected at compile time by CI, for example:
///
///     flutter build apk --dart-define=APP_VERSION=0.1.0+42 --dart-define=GIT_SHA=abc1234
///
/// Local builds show "dev". Shown on screen so you can check which build is
/// installed on each device.
abstract final class BuildInfo {
  static const String version = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'dev',
  );
  static const String gitSha = String.fromEnvironment('GIT_SHA');

  static String get label => gitSha.isEmpty ? version : '$version · $gitSha';
}
