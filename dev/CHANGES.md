# Project Changes

## 2026-12-09

- Migrated the legacy `.devin` agent configuration to `.agents`: durable project rules are consolidated in `AGENTS.md`, and the Playwright/dev-server workflows now use the standard `.agents/skills/<name>/SKILL.md` layout.
- Verified the signed Android 7.3 release bundle (`versionCode 44`) with bundletool: it contains `minSdkVersion 26` and `targetSdkVersion 37`, so it already satisfies the Google Play API 36 minimum. Copied the verified artifact to `download/Lalumo_v7.3.aab` for upload. The release verification workflow is documented in `.agents/skills/android-release/SKILL.md`.
