// Keep aligned with pubspec.yaml; checked by verify-release-source.py.
// Test builds for the updater (0.7.80+10, 0.7.81+11) pass their own with
// --dart-define=SALAPIYA_VERSION_OVERRIDE=…; every other build reads this one.
const salapiyaReleaseVersion = String.fromEnvironment(
  'SALAPIYA_VERSION_OVERRIDE',
  defaultValue: '0.8.0+20',
);
