#!/usr/bin/env bash
# Decides which jobs in ci.yml a change needs (job "changes").
#
# Reads the changed paths, one per line, on stdin. Prints flutter=, android=,
# spike=, relay= and docs_only= as true or false, for $GITHUB_OUTPUT.
#
# - Documentation only (*.md anywhere): none of the four jobs; the quick
#   check in "changes" is enough. Not documentation here, because a test in
#   test/ reads the file (test-ci-scripts.sh checks that every file a test
#   names is in this list or runs the Flutter job anyway): LICENSE, which
#   Flutter puts in the app's license notices (NOTICES); docs/butikstexter.md
#   and docs/hemsida.md, the store and website texts
#   (test/security/store_texts_test.dart, F11); CHANGELOG.md
#   (test/release/changelog_test.dart, F12); and README.md and SECURITY.md,
#   where, as in docs/hemsida.md, the signing certificate's fingerprint is
#   checked (test/release/fingerprint_test.dart, F13). Before the audit of 2026-11
#   those three counted as documentation, so a wrong fingerprint written in
#   G9 would have passed CI. docs/integritetspolicy.md and
#   docs/data-safety.md are read by the wording test too (F16 d-6).
# - Anything else runs "flutter": its tests also read files outside lib/ and
#   test/ (android/app/src/main/kotlin, spike/vodozemac/pubspec.yaml, relay/).
# - "android" (the emulator): lib/, test/ (integration_test/ imports from
#   it), integration_test/, android/, pubspec.yaml, pubspec.lock, Rust files
#   and the license page's list of Android libraries, which that job checks
#   (assets/licenses/android.txt, 0012).
# - "spike": spike/ and Rust files.
# - "relay": relay/.
# - ci.yml and .github/scripts/: everything.
# An empty list (the diff could not be made) also runs everything.
set -euo pipefail

flutter=false android=false spike=false relay=false docs_only=true seen=false
while IFS= read -r f; do
  [ -n "$f" ] || continue
  seen=true
  case "$f" in
    docs/butikstexter.md | docs/hemsida.md | CHANGELOG.md | README.md | SECURITY.md) ;;
    docs/integritetspolicy.md | docs/data-safety.md) ;;
    *.md) continue ;;
  esac
  docs_only=false
  flutter=true
  rust=false
  case "$f" in
    *.rs | Cargo.toml | */Cargo.toml | Cargo.lock | */Cargo.lock | rust-toolchain* | */rust-toolchain*) rust=true ;;
  esac
  case "$f" in
    .github/workflows/ci.yml | .github/scripts/*) android=true spike=true relay=true ;;
    lib/* | test/* | integration_test/* | android/* | pubspec.yaml | pubspec.lock | assets/licenses/android.txt) android=true ;;
    spike/*) spike=true ;;
    relay/*) relay=true ;;
  esac
  if [ "$rust" = true ]; then
    android=true spike=true
  fi
done

if [ "$seen" = false ]; then
  flutter=true android=true spike=true relay=true docs_only=false
fi

printf 'flutter=%s\nandroid=%s\nspike=%s\nrelay=%s\ndocs_only=%s\n' \
  "$flutter" "$android" "$spike" "$relay" "$docs_only"
