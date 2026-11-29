#!/usr/bin/env bash
# Demo Day: one command → local validator with creator_pay + seeded data + web app.
#   ./15_demo_day/demo.sh            # from the repo root
#   ./15_demo_day/demo.sh --check    # preflight only (toolchain, build artifacts, ports)
# Ctrl+C stops everything.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PARENT="$(cd "$HERE/.." && pwd)"
if [ -f "$PARENT/package.json" ] && [ -d "$PARENT/programs" ]; then
  CAP="$PARENT"
elif [ -d "$PARENT/14_capstone_creator_pay" ]; then
  CAP="$PARENT/14_capstone_creator_pay"
elif [ -d "$PARENT/solana_cli_practice-main/14_capstone_creator_pay" ]; then
  CAP="$PARENT/solana_cli_practice-main/14_capstone_creator_pay"
else
  echo "✗ 14_capstone_creator_pay directory not found" >&2
  exit 1
fi
ROOT="$(cd "$CAP/.." && pwd)"
PROGRAM_ID="Fv3WvmspvcUCd7HJ8Kb2NeNvmTXmuEFvF2qVZqBsRQkV"
LEDGER="${TMPDIR:-/tmp}/creator-pay-demo-ledger"

fail() { echo "✗ $*" >&2; exit 1; }
ok() { echo "✓ $*"; }

# ---- preflight ---------------------------------------------------------------------------
command -v solana-test-validator >/dev/null || fail "solana-test-validator not found (see README → Требования)"
command -v node >/dev/null || fail "node not found"
[ -f "$CAP/target/deploy/creator_pay.so" ] || fail "creator_pay.so missing: cd 14_capstone_creator_pay && anchor build"
[ -f "$HOME/.config/solana/id.json" ] || fail "no wallet: solana-keygen new -o ~/.config/solana/id.json"
[ -d "$CAP/node_modules" ] || (cd "$CAP" && npm install --silent)
[ -d "$CAP/app/node_modules" ] || (cd "$CAP/app" && npm install --silent)
for port in 8899 5174; do
  if lsof -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then fail "port $port is busy (another validator/dev server running?)"; fi
done
ok "preflight passed"
[ "${1:-}" = "--check" ] && exit 0

# ---- run ---------------------------------------------------------------------------------
PIDS=()
cleanup() { echo; echo "Stopping demo…"; for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap cleanup EXIT INT TERM

solana-test-validator --reset --quiet --ledger "$LEDGER" --bpf-program "$PROGRAM_ID" "$CAP/target/deploy/creator_pay.so" &
PIDS+=($!)
for _ in $(seq 1 60); do
  curl -s -X POST -H 'Content-Type: application/json' -d '{"jsonrpc":"2.0","id":1,"method":"getHealth"}' http://127.0.0.1:8899 | grep -q '"ok"' && break
  sleep 1
done
ok "validator up (creator_pay preloaded at $PROGRAM_ID)"

(cd "$CAP" && npx tsx scripts/seed_demo.ts)
ok "demo data seeded"

(cd "$CAP/app" && npx vite --port 5174 --strictPort) &
PIDS+=($!)
sleep 3
ALICE=$(node -e "console.log(require('$CAP/app/public/demo.json').creators[0].authority)")
echo
echo "════════════════════════════════════════════════════════════════"
echo "  Creator Pay is live:  http://localhost:5174"
echo "  Creator page (@alice): http://localhost:5174/#/c/$ALICE"
echo "  Fund a browser wallet: (cd 14_capstone_creator_pay && npx tsx scripts/faucet.ts <address>)"
echo "════════════════════════════════════════════════════════════════"
wait
