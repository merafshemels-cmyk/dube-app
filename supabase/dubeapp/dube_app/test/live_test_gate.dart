/// Opt-in gate for tests that talk to a real Supabase project.
///
/// Live integration and account-deletion tests CREATE and DELETE real data
/// (auth users, profiles, transactions, payments, shops, device tokens) and
/// therefore are DISABLED by default. They only run when the test binary is
/// compiled with `--dart-define=RUN_LIVE_TESTS=true` AND the credentials
/// (SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY / SUPABASE_SECRET_KEY, or a
/// `.env` file) point at a NON-production Supabase project.
library;

/// True only when the build was compiled with
/// `--dart-define=RUN_LIVE_TESTS=true`.
const bool runLiveTests =
    bool.fromEnvironment('RUN_LIVE_TESTS', defaultValue: false);

/// The production project URL. Live tests refuse to run against it.
const String productionSupabaseUrl = 'https://kablxxusmcqavttlcrqr.supabase.co';

/// Reason reported for skipped live tests so developers know how to enable
/// them (and how to keep production safe).
const String liveTestsSkipReason = 'Live tests are disabled by default. To '
    'run them, pass --dart-define=RUN_LIVE_TESTS=true and point SUPABASE_URL / '
    'SUPABASE_PUBLISHABLE_KEY / SUPABASE_SECRET_KEY (or the repo .env file) at '
    'a NON-production Supabase project.';

/// Throws when [url] is empty or is the known production project, so live
/// tests refuse to touch production even if someone explicitly enables them.
/// Usage: call this from `setUpAll`, i.e. before any live test body runs.
void ensureSafeLiveTestTarget(String url) {
  if (url.isEmpty) {
    throw StateError(
        'Live tests are enabled but no SUPABASE_URL is configured. Point the '
        'credentials at a NON-production Supabase project.');
  }
  if (url == productionSupabaseUrl) {
    throw StateError(
        'Live tests are enabled but SUPABASE_URL points at the production '
        'project ($url). Refusing to run against production. Point the '
        'credentials at a NON-production Supabase project.');
  }
}