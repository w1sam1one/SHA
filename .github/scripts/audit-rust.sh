#!/usr/bin/env bash
# Compares the Rust crates that flutter_vodozemac builds (its own Cargo.lock,
# which Dependabot does not see) with the known vulnerabilities in the
# RustSec database (ci.yml, job "audit"; kodgranskningen 2026-12-07,
# finding 5). Needs cargo-audit. Run from the repository's root.
#
# The version and the checksum of the plugin come from pubspec.lock, so it is
# always the Cargo.lock of the version the app is built with.
set -euo pipefail

# Vulnerabilities that have been read and do not reach the app. Each has a
# reason, and goes when the plugin is updated. Never add one without reading
# the advisory and how vodozemac uses the crate.
ignored=(
  # curve25519-dalek 5.0.0, wrong results in the AVX-512 backend. Only
  # x86_64, and only when built for AVX-512, which the app is not: phones
  # are arm64, and the emulator build sets no such flag. X25519 is not
  # affected on any backend.
  RUSTSEC-2026-0620
  # serde_json 1.0.154, three bugs in Value and RawValue and in maps with
  # bool keys. vodozemac's own code reads JSON in one place, its pickles
  # (src/utilities/mod.rs), after they are decrypted and into its own types:
  # nothing from a contact or the server. The rest is build tools.
  RUSTSEC-2026-0649
  RUSTSEC-2026-0650
  RUSTSEC-2026-0659
)

field() {
  awk -v want="$1" '
    /^  [^ ]/ { inside = ($0 == "  flutter_vodozemac:") }
    inside && $1 == want ":" { gsub(/"/, "", $2); print $2; exit }
  ' pubspec.lock
}
version="$(field version)"
sha256="$(field sha256)"
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$sha256" =~ ^[0-9a-f]{64}$ ]]; then
  echo "flutter_vodozemac's version and checksum were not found in pubspec.lock"
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/plugin.tar.gz" \
  "https://pub.dev/api/archives/flutter_vodozemac-$version.tar.gz"
echo "$sha256  $tmp/plugin.tar.gz" | sha256sum -c -
tar -xzf "$tmp/plugin.tar.gz" -C "$tmp" rust/Cargo.lock

args=()
for id in "${ignored[@]}"; do args+=(--ignore "$id"); done
# Fails on a vulnerability. An unmaintained or withdrawn crate is only
# printed.
cargo audit --file "$tmp/rust/Cargo.lock" "${args[@]}"
