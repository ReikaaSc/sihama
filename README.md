# SIHAMA

SIHAMA is a Flutter application for reporting crop pests and diseases, reviewing
reports, and browsing or managing agricultural products for Pelapor, Penyuluh,
and Mitra Toko.

## Online service

The app launched through `lib/main.dart` uses Supabase Authentication,
PostgreSQL, and Storage. Reports, products, profiles, notifications, and orders
are read from the online service; the production app requires an internet
connection. SQLite is retained as a local repository implementation for
development and tests; it is not an automatic offline-sync queue.

Before running online, follow [the Supabase setup guide](supabase/README.md) to
apply the consolidated `schema.sql` to the SIHAMA Supabase project and run
`seed.sql` only when initial reference data is needed. Supply the public client
configuration with `--dart-define=SUPABASE_URL=...` and
`--dart-define=SUPABASE_PUBLISHABLE_KEY=...`. Never put a Supabase `service_role`
key in the mobile app.

The physical database ERD is available in [docs/erd-fisik.md](docs/erd-fisik.md).
The application structure chart is available in [docs/structure-chart.md](docs/structure-chart.md).
The end-to-end backend flow from the APK to Supabase is documented in [docs/alur-backend-apk-ke-supabase.md](docs/alur-backend-apk-ke-supabase.md).
Feature-specific Supabase flows are documented in [docs/alur-feature-supabase.md](docs/alur-feature-supabase.md).

Self-registration is for Pelapor. Penyuluh and Mitra Toko accounts and their
roles must be managed by an administrator. Configure email confirmation,
redirect URLs, and email delivery in Supabase before enabling public sign-up.

## Source architecture and auth storage

The app bootstrap lives in `lib/main.dart`, while `lib/app.dart` composes the
root application. Cross-feature configuration, theme, constants, and secure
session storage are in `lib/core/`; business modules are grouped under
`lib/features/`, with shared models, repository contracts, and widgets under
`lib/shared/`.

Supabase sessions and PKCE verifiers use `flutter_secure_storage`. On first
startup, matching legacy values in `SharedPreferences` are migrated and
removed. Client-side keys are public by design; every database and storage
operation must still be constrained by tested Supabase RLS policies.

## Run and test

```powershell
flutter pub get
flutter run
flutter test
flutter analyze
```

## Build Android APK

```powershell
flutter build apk --debug
```

Release builds use the selected application ID `com.app.sihama` and require a
private Android upload key. Confirm the ID is available in Play Console before
creating the app; package names cannot be changed after the app is created.
Create `android/key.properties` from `android/key.properties.example`. The
signing properties and keystore are ignored by Git. Gradle intentionally
rejects a release build if signing values are missing; do not use a debug key
for Play Store distribution.

```powershell
flutter build appbundle --release `
  --dart-define=SUPABASE_URL=... `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=...
```

Before publishing, also provide a public privacy policy, complete Google Play's
Data safety disclosures, configure account deletion and email delivery, and
test RLS, account lifecycle, and core workflows against the production
Supabase project.
