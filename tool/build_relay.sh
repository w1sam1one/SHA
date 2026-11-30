#!/usr/bin/env bash
# Builds the relay for the chain tests (P7, test/chain/): build/relay/relay,
# and the TLS test server build/relay/tlsprobe (relay/tlsprobe).
# Needs Go (relay/go.mod).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/relay
(cd relay && go build -trimpath -o ../build/relay/relay . &&
  go build -trimpath -o ../build/relay/tlsprobe ./tlsprobe)
echo "build/relay/relay"
