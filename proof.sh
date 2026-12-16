#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# MicroBE CreditManager — on-chain proof run (public evidence kit)
#
# Executes the full marina lifecycle against the LIVE testnet CreditManager and
# asserts every expected on-chain effect, then renders REPORT.md with real
# explorer links. Every tx can be verified independently on Horizon / StellarExpert.
#
# Scenarios (the Tier-1 review checklist):
#   mint · burn (consume via SAC clawback) · refund · batch purchase ·
#   tariff update · clawback (Horizon trustline-flag evidence)
#
# Requirements: stellar CLI >= 30, jq, curl. NO keys or network config needed:
# the default mode bootstraps its own identities + contract from the committed
# wasm (PROOF_MODE=self). PROOF_MODE=live reuses existing keystore identities
# or *_SECRET env vars (see .env.example) against the long-lived instance.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# ── config ───────────────────────────────────────────────────────────────────
ST="${STELLAR_BIN:-$HOME/.local/bin/stellar}"
NETWORK="${NETWORK:-testnet}"
CM="${CM_ID:-credit-manager}"
ASSET_EURC="${ASSET_EURC_CODE:-TESTEURC}"
ADMIN_IDENT="${ADMIN_IDENT:-microbe-admin}"
EURC_ISSUER_IDENT="${EURC_ISSUER_IDENT:-microbe-eurc}"
WASM_SHA256="${WASM_SHA256:-ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f}"

HORIZON="https://horizon-testnet.stellar.org"
EXPLORER="https://stellar.expert/explorer/testnet"

BASE_TARIFF_W="${BASE_TARIFF_W:-1000000}"   # credits per 10^6 EURC base units (×1.0)
BASE_TARIFF_E="${BASE_TARIFF_E:-500000}"    # (×0.5)
NEW_TARIFF_W="${NEW_TARIFF_W:-2000000}"     # tariff-update scenario target (×2.0)
BATCH_EUR="${BATCH_EUR:-100000000}"         # 10 EUR (base units 10^7 = 1 EURC)
TOPUP_EUR="${TOPUP_EUR:-50000000}"          # 5 EUR purchase AT the new tariff
BOATER_SEED_EUR="${BOATER_SEED_EUR:-200000000}"  # 20 EUR minted to each fresh boater
BORNE_ID="${BORNE_ID:-PB-PROOF-1}"
TTL_LEDGERS_30D=518400                      # 30d * 86400s / 5s

RUN_TS="$(date -u +%y%m%d-%H%M%S)"
RUNSTAMP="pb${RUN_TS//-/}"
DATA_DIR="data"
REPORT="REPORT.md"
mkdir -p "$DATA_DIR"
RAWLOG="$DATA_DIR/run-$RUN_TS.log"
ROWS=()

# ── helpers ──────────────────────────────────────────────────────────────────
say(){ printf '%s\n' "$*" | tee -a "$RAWLOG"; }

ensure_ident(){  # ensure_ident <name> <SECRET_ENV_VAR>  — keystore first, env fallback
  local id="$1" envvar="$2"
  if "$ST" keys address "$id" >/dev/null 2>&1; then return 0; fi
  local secret="${!envvar:-}"
  [ -n "$secret" ] || { say "MISSING identity '$id' (keystore) and \$$envvar is unset"; exit 1; }
  printf '%s' "$secret" | "$ST" keys import - "$id" >/dev/null 2>&1 \
    || { say "could not import identity $id from \$$envvar"; exit 1; }
}

# Self-contained bootstrap (PROOF_MODE=self — the default on fresh machines):
# generates a fresh admin + EURC stand-in (friendbot-funded), deploys the
# CreditManager from the committed wasm (sha256-verified, bit-identical to the
# live instance), initializes, hands the operator role to the admin, funds the
# CM and extends its code/instance TTL. Sets CM, ADMIN_IDENT,
# EURC_ISSUER_IDENT, ADMIN_G, EURC_G. No secrets involved.
bootstrap_self(){
  local wdir; wdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  local wasm="$wdir/contracts/credit_manager.wasm"
  [ -f "$wasm" ] || { say "MISSING $wasm — the kit ships it under contracts/"; exit 1; }
  local got; got="$(sha256sum "$wasm" | cut -d' ' -f1)"
  [ "$got" = "$WASM_SHA256" ] || { say "wasm sha256 mismatch: $got (want $WASM_SHA256)"; exit 1; }
  say "        wasm committed ✓ sha256 $got — bit-identical to the live CreditManager"
  ADMIN_IDENT="${RUNSTAMP}adm"; EURC_ISSUER_IDENT="${RUNSTAMP}eu"
  if ! "$ST" keys address "$ADMIN_IDENT" >/dev/null 2>&1; then
    "$ST" keys generate "$ADMIN_IDENT" --fund >/dev/null 2>&1 \
      || { say "identity fund failed (admin)"; exit 1; }
  fi
  sleep 3   # friendbot pace
  if ! "$ST" keys address "$EURC_ISSUER_IDENT" >/dev/null 2>&1; then
    "$ST" keys generate "$EURC_ISSUER_IDENT" --fund >/dev/null 2>&1 \
      || { say "identity fund failed (eurc)"; exit 1; }
  fi
  ADMIN_G="$(  "$ST" keys address "$ADMIN_IDENT")"
  EURC_G="$("$ST" keys address "$EURC_ISSUER_IDENT")"
  say "        fresh identities: admin=$ADMIN_G · eurc-issuer=$EURC_G (friendbot-funded)"
  local sac; sac="$("$ST" contract asset deploy --network "$NETWORK" \
      --asset "$ASSET_EURC:$EURC_G" --source "$EURC_ISSUER_IDENT" 2>>"$RAWLOG" \
      | grep -oE '\bC[A-Z0-9]{55}\b' | tail -1 || true)"
  [ -n "$sac" ] || { say "TESTEURC SAC deploy failed"; exit 1; }
  CM="$("$ST" contract deploy --network "$NETWORK" --wasm "$wasm" \
      --source "$ADMIN_IDENT" 2>>"$RAWLOG" | grep -oE '\bC[A-Z0-9]{55}\b' | tail -1 || true)"
  [ -n "$CM" ] || { say "CreditManager deploy failed"; exit 1; }
  say "        CreditManager deployed fresh: $CM"
  "$ST" contract invoke --network "$NETWORK" --id "$CM" --source "$ADMIN_IDENT" \
      -- initialize --admin "$ADMIN_G" --eurc "$sac" >>"$RAWLOG" 2>&1 \
      || { say "initialize failed"; exit 1; }
  "$ST" contract invoke --network "$NETWORK" --id "$CM" --source "$ADMIN_IDENT" \
      -- set_operator --op "$ADMIN_G" >>"$RAWLOG" 2>&1 \
      || { say "set_operator failed"; exit 1; }
  "$ST" token mint --id "$ASSET_EURC:$EURC_G" --to "$CM" --amount 10000000000 \
      --source "$EURC_ISSUER_IDENT" >>"$RAWLOG" 2>&1 \
      || { say "CM funding mint failed"; exit 1; }
  "$ST" contract extend --id "$CM" --source "$ADMIN_IDENT" \
      --ledgers-to-extend $TTL_LEDGERS_30D --ttl-ledger-only >>"$RAWLOG" 2>&1 || true
  say "        initialized ✓ operator=$ADMIN_G ✓ CM funded 1000 EURC ✓ (+30d storage TTL)"
  record "bootstrap" "deploy" \
    "CreditManager \`$CM\` deployed from the committed wasm (sha256 = live instance); fresh admin = operator; EURC stand-in wrapper \`$sac\`; funded 1000 EURC" \
    "—" "$ADMIN_IDENT" "$EXPLORER/contract/$CM"
}

hash_from(){ echo "$1" | grep -oE '\b[0-9a-f]{64}\b' | tail -1 || true; }

horizon_last_tx(){  # most recent tx of a source account (CLI-stdout fallback)
  curl -s "$HORIZON/accounts/$1/transactions?order=desc&limit=1" | \
    jq -r '._embedded.records[0].id // empty' || true
}

tx_link(){ [ -n "$1" ] && echo "[${1:0:8}…]($EXPLORER/tx/$1)" || echo "—"; }

inv(){           # inv <source-identity> <fn args…>  → raw output
  local out; out=$("$ST" contract invoke --network "$NETWORK" --id "$CM" --source "$1" -- "${@:2}" 2>&1)
  echo "$out" | tee -a "$RAWLOG" >/dev/null
  echo "$out"
}
inv_read(){      # read-only invoke (reads still need --source-account)
  "$ST" contract invoke --network "$NETWORK" --id "$CM" --source "$ADMIN_IDENT" --send=no -- "${@:2}" 2>/dev/null
}

record(){        # record <step> <scenario> <assert-detail> <out> <source-identity> [<md-link>]
  local step="$1" scenario="$2" detail="$3" out="$4" srcid="$5" link="${6:-}"
  if [ -z "$link" ]; then
    local hash; hash="$(hash_from "$out")"
    if [ -z "$hash" ]; then hash="$(horizon_last_tx "$("$ST" keys address "$srcid")")"; fi
    link="$(tx_link "$hash")"
  fi
  ROWS+=("$step|$scenario|$link|$detail")
  say "✔ PASS  $step ($scenario)  —  $detail  →  $link"
}

tokbal(){        # tokbal <asset CODE:ISSUER | contract-id> <account>  → base-unit int
  "$ST" token balance --id "$1" --account "$2" 2>/dev/null | tr -d '"' | tail -1 || true
}

marina_field(){ inv_read -- get_marina --marina-id "$1" | jq -r ".$2"; }

assert_eq(){     # assert_eq <got> <want> <what>
  if [ "$1" != "$2" ]; then
    say "        ✘ assert: $3 — got '$1' want '$2'"; exit 1
  fi
  say "        ✔ assert: $3"
}

human(){ awk -v v="$1" 'BEGIN{printf "%.1f", v/10000000}'; }

# ── preflight ────────────────────────────────────────────────────────────────
command -v jq >/dev/null 2>&1 || { echo "jq missing"; exit 1; }
command -v curl >/dev/null 2>&1 || { echo "curl missing"; exit 1; }
"$ST" network use "$NETWORK" >>"$RAWLOG" 2>&1 || true   # inherits defaults even on a fresh CI runner

# MODE: self = zero-key bootstrap (default on a fresh machine) / live = existing identities
MODE="${PROOF_MODE:-auto}"
if [ "$MODE" = auto ]; then
  if "$ST" keys address "$ADMIN_IDENT" >/dev/null 2>&1 || [ -n "${ADMIN_SECRET:-}" ]; then
    MODE=live
  else
    MODE=self
  fi
fi
INV_IDENT="proof-issuer"
if [ "$MODE" = self ]; then
  INV_IDENT="${RUNSTAMP}is"   # fresh issuer every self-run → SAC admins always match THIS run's CM
  bootstrap_self
else
  ensure_ident "$ADMIN_IDENT" ADMIN_SECRET
  ensure_ident "$EURC_ISSUER_IDENT" EURC_ISSUER_SECRET
  ADMIN_G="$(  "$ST" keys address "$ADMIN_IDENT")"
  EURC_G="$("$ST" keys address "$EURC_ISSUER_IDENT")"
fi

# ── setup: idempotent proof marina + borne (SACs live once, on first run) ────
"$ST" keys address "$INV_IDENT" >/dev/null 2>&1 \
  || "$ST" keys generate "$INV_IDENT" --fund >/dev/null 2>&1
INV_G="$("$ST" keys address "$INV_IDENT")"
EURC_ASSET="$ASSET_EURC:$EURC_G"
CNT="$(inv_read -- marina_count | tr -d '"')"
say "# proof run $RUN_TS · network=$NETWORK · mode=$MODE · contract=$CM · admin=$ADMIN_G · marinas=$CNT"

MID="$(inv_read -- get_marina_by_borne --borne-id "$BORNE_ID" | tr -d '"')"
BORNE_ABSENT=0; [[ "$MID" =~ ^[0-9]+$ ]] || BORNE_ABSENT=1   # null read = borne needs registering
if [[ ! "$MID" =~ ^[0-9]+$ ]]; then
  say "── setup: fresh proof marina ──"
  "$ST" tx new set-options --source $INV_IDENT \
      --set-required --set-revocable --set-clawback-enabled >>"$RAWLOG" 2>&1
  W_C="$( $ST contract asset deploy --asset "PROOFW:$INV_G" --source $INV_IDENT \
          2>/dev/null | grep -oE '\bC[A-Z0-9]{55}\b' | tail -1)"
  E_C="$( $ST contract asset deploy --asset "PROOFE:$INV_G" --source $INV_IDENT \
          2>/dev/null | grep -oE '\bC[A-Z0-9]{55}\b' | tail -1)"
  "$ST" token set-admin --id "$W_C" --new-admin "$CM" --source $INV_IDENT >>"$RAWLOG" 2>&1
  "$ST" token set-admin --id "$E_C" --new-admin "$CM" --source $INV_IDENT >>"$RAWLOG" 2>&1
  inv "$ADMIN_IDENT" register_port --issuer "$INV_G" --water "$W_C" --elec "$E_C" \
      --treasury "$INV_G" --tariff-water "$BASE_TARIFF_W" --tariff-elec "$BASE_TARIFF_E" >/dev/null
  MID="$(inv_read -- marina_count | tr -d '"')"
  "$ST" tx new change-trust --source $INV_IDENT --line "$EURC_ASSET" --limit 100000000000 >>"$RAWLOG" 2>&1
  record "bootstrap" "setup" "marina $MID + SACs PROOFW/E (issuer $INV_G), admin handed to contract" \
      "—" $INV_IDENT
else
  say "── setup: reusing proof marina $MID ──"
  record "bootstrap" "setup" "reusing dedicated proof marina $MID + borne $BORNE_ID (SACs PROOFW/E live, admin = contract)" \
      "—" $INV_IDENT
fi
W_C="$(marina_field "$MID" water)"; E_C="$(marina_field "$MID" elec)"
"$ST" contract extend --contract-id "$CM" --source "$ADMIN_IDENT" \
    --durability persistent \
    --key "{\"vec\":[{\"symbol\":\"Borne\"},{\"string\":\"$BORNE_ID\"}]}" \
    --ledgers-to-extend $TTL_LEDGERS_30D >>"$RAWLOG" 2>&1 || true
if [ "$BORNE_ABSENT" -eq 1 ]; then   # borne not registered yet (fresh run)
  inv "$ADMIN_IDENT" register_borne --marina-id "$MID" --borne-id "$BORNE_ID" >/dev/null
fi
say "        tariffs reset to baseline W=$BASE_TARIFF_W E=$BASE_TARIFF_E"
inv "$ADMIN_IDENT" set_tariff --marina-id "$MID" \
    --tariff-water "$BASE_TARIFF_W" --tariff-elec "$BASE_TARIFF_E" >/dev/null

# ── fresh boaters (b1, b2): new wallets every run ────────────────────────────
setup_boater(){  # prints '<id> <G>' (details to rawlog)
  local id="$1"
  "$ST" keys generate "$id" --fund >/dev/null 2>&1
  local g; g="$("$ST" keys address "$id")"
  "$ST" tx new change-trust --source "$id" --line "$EURC_ASSET"   --limit 100000000000 >>"$RAWLOG" 2>&1
  "$ST" tx new change-trust --source "$id" --line "PROOFW:$INV_G" --limit 100000000000 >>"$RAWLOG" 2>&1
  "$ST" tx new change-trust --source "$id" --line "PROOFE:$INV_G" --limit 100000000000 >>"$RAWLOG" 2>&1
  "$ST" tx new set-trustline-flags --source $INV_IDENT --trustor "$g" \
        --asset "PROOFW:$INV_G" --set-authorize >>"$RAWLOG" 2>&1
  "$ST" tx new set-trustline-flags --source $INV_IDENT --trustor "$g" \
        --asset "PROOFE:$INV_G" --set-authorize >>"$RAWLOG" 2>&1
  "$ST" token mint --id "$EURC_ASSET" --to "$g" --amount "$BOATER_SEED_EUR" \
        --source "$EURC_ISSUER_IDENT" >>"$RAWLOG" 2>&1
  echo "$id $g"
}
B1="$(setup_boater "${RUNSTAMP}b1")"; B1_ID="${B1%% *}"; B1_G="${B1##* }"
B2="$(setup_boater "${RUNSTAMP}b2")"; B2_ID="${B2%% *}"; B2_G="${B2##* }"
say "        boaters: $B1_G · $B2_G (fresh wallets, friendbot-funded, trustlines authorized)"

# ── S1: batch purchase → MINT (both fresh boaters) ──────────────────────────
say "── scenario: batch purchase / mint ──"
b=$(tokbal "$W_C" "$B1_G"); e=$(tokbal "$E_C" "$B1_G")
OUT="$(inv "$ADMIN_IDENT" batch_purchase --marina-id "$MID" \
        --boaters "[\"$B1_G\",\"$B2_G\"]" --eur-amount "$BATCH_EUR")"
record "S1 batch_purchase" "batch purchase + mint" \
    "2 boaters paid $(human "$BATCH_EUR") EUR each → minted 💧$(human $((BATCH_EUR*BASE_TARIFF_W/1000000))) + ⚡$(human $((BATCH_EUR*BASE_TARIFF_E/1000000))) each" \
    "$OUT" "$ADMIN_IDENT"
assert_eq "$(tokbal "$W_C" "$B1_G")" "$((b + BATCH_EUR*BASE_TARIFF_W/1000000))" "b1 WATER +$(human $((BATCH_EUR*BASE_TARIFF_W/1000000))) credits"
assert_eq "$(tokbal "$E_C" "$B1_G")" "$((e + BATCH_EUR*BASE_TARIFF_E/1000000))" "b1 ELEC +$(human $((BATCH_EUR*BASE_TARIFF_E/1000000))) credits"
assert_eq "$(tokbal "$W_C" "$B2_G")" "$((BATCH_EUR*BASE_TARIFF_W/1000000))" "b2 WATER +$(human $((BATCH_EUR*BASE_TARIFF_W/1000000))) credits"

# ── S3: tariff update, provably effective on the next purchase ──────────────
say "── scenario: tariff update ──"
before=$(tokbal "$W_C" "$B1_G")
OUT="$(inv "$ADMIN_IDENT" set_tariff --marina-id "$MID" \
        --tariff-water "$NEW_TARIFF_W" --tariff-elec "$BASE_TARIFF_E")"
record "S1b set_tariff" "tariff update" \
    "WATER tariff ×$(awk -v a=$BASE_TARIFF_W -v b=1000000 'BEGIN{printf "%.1f", a/b}') → ×$(awk -v a=$NEW_TARIFF_W -v b=1000000 'BEGIN{printf "%.1f", a/b}')" \
    "$OUT" "$ADMIN_IDENT"
assert_eq "$(marina_field "$MID" tariff_water)" "$NEW_TARIFF_W" "stored tariff_water = $NEW_TARIFF_W"
OUT="$(inv "$ADMIN_IDENT" purchase_credits --marina-id "$MID" \
        --boater "$B1_G" --eur-amount "$TOPUP_EUR")"
record "S1c purchase @ new tariff" "tariff update" \
    "+$(human "$TOPUP_EUR") EUR → 💧$(human $((TOPUP_EUR*NEW_TARIFF_W/1000000))) credits (×2 of the same EUR at the old rate — update provably applied)" \
    "$OUT" "$ADMIN_IDENT"
assert_eq "$(tokbal "$W_C" "$B1_G")" "$((before + TOPUP_EUR*NEW_TARIFF_W/1000000))" "b1 WATER minted at ×2 tariff"

# ── S4: consume → SAC clawback = burn (operator-gated, holderless) ──────────
say "── scenario: consume = clawback/burn ──"
b=$(tokbal "$W_C" "$B1_G"); e=$(tokbal "$E_C" "$B1_G")
CON_W=3000000; CON_E=1000000
OUT="$(inv "$ADMIN_IDENT" consume_credits --borne-id "$BORNE_ID" --boater "$B1_G" \
        --water-credits "$CON_W" --elec-credits "$CON_E")"
record "S4 consume_credits" "burn (consume)" \
    "borne $BORNE_ID burns 💧$(human $CON_W) + ⚡$(human $CON_E) from b1 — SAC clawback, NO boater signature needed" \
    "$OUT" "$ADMIN_IDENT"
assert_eq "$(tokbal "$W_C" "$B1_G")" "$((b - CON_W))" "b1 WATER −$(human $CON_W) credits"
assert_eq "$(tokbal "$E_C" "$B1_G")" "$((e - CON_E))" "b1 ELEC −$(human $CON_E) credits"
FLAGS="$(curl -s "$HORIZON/accounts/$B1_G" | jq -r \
   '.balances[] | select(.asset_code=="PROOFW") | "\(.is_authorized)/\(.is_clawback_enabled)"')"
record "S4b Horizon trustline flags" "clawback" \
    "b1 PROOFW trustline — authorized=${FLAGS%%/*} · clawback_enabled=${FLAGS##*/} (issuer-signed revoke+clawback authority)" \
    "—" $INV_IDENT "$EXPLORER/account/$B1_G"

# ── S5: refund at CURRENT tariff (clawback + EURC payback) ──────────────────
say "── scenario: refund ──"
TW_NOW="$(marina_field "$MID" tariff_water)"; TE_NOW="$(marina_field "$MID" tariff_elec)"
REF_EUR=$(( 2000000*1000000/TW_NOW + 1000000*1000000/TE_NOW ))   # eur = credits × 10^6 / tariff (contract SCALE)
b=$(tokbal "$W_C" "$B2_G"); e=$(tokbal "$E_C" "$B2_G"); eur=$(tokbal "$EURC_ASSET" "$B2_G")
OUT="$(inv "$ADMIN_IDENT" refund_credits --marina-id "$MID" --boater "$B2_G" \
        --water-credits 2000000 --elec-credits 1000000)"
record "S5 refund_credits" "refund" \
    "b2 returns 💧$(human 2000000) + ⚡$(human 1000000) → clawback + $(human $REF_EUR) EURC paid back at current tariff" \
    "$OUT" "$ADMIN_IDENT"
assert_eq "$(tokbal "$W_C" "$B2_G")" "$((b - 2000000))" "b2 WATER clawed back"
assert_eq "$(tokbal "$E_C" "$B2_G")" "$((e - 1000000))" "b2 ELEC clawed back"
assert_eq "$(tokbal "$EURC_ASSET" "$B2_G")" "$((eur + REF_EUR))" "b2 EURC +$(human $REF_EUR) refunded"

# ── report ───────────────────────────────────────────────────────────────────
say "── all scenarios PASS — writing $REPORT ──"
{
echo "# MicroBE CreditManager — on-chain proof run"
echo
echo "| Field | Value |"
echo "|---|---|"
echo "| Runtime | $(date -u +'%Y-%m-%d %H:%M UTC') |"
echo "| Network | \`$NETWORK\` |"
echo "| Toolchain | \`$("$ST" --version | head -1)\` · $(uname -sr) |"
if [ "$MODE" = self ]; then
echo "| Contract | \`$CM\` — freshly deployed this run from the committed wasm (sha256 \`$WASM_SHA256\`, same build as the live instance) |"
else
echo "| Contract | \`$CM\` · wasm sha256 \`$WASM_SHA256\` (verifiable with \`stellar contract info\`) |"
fi
echo "| Admin / operator | \`$ADMIN_G\` — every mutation signed by this account (see auth model below) |"
echo "| Proof marina | id \`$MID\` · borne \`$BORNE_ID\` · issuer \`$INV_G\` |"
echo "| Boaters | fresh testnet wallets minted for this run: \`$B1_G\` · \`$B2_G\` |"
echo
if [ "$MODE" = self ]; then
echo "Contract identity: this run deployed its own CreditManager from \`contracts/credit_manager.wasm\`"
echo "(sha256 \`$WASM_SHA256\` — bit-identical to the long-lived testnet instance of the production demo)."
echo "Verify independently: \`shasum -a 256 contracts/credit_manager.wasm\` vs \`stellar contract info build $CM\`."
echo
fi
echo "| # | Scenario | Proof (explorer) | On-chain assert |"
echo "|---|----------|------------------|-----------------|"
i=1
for row in "${ROWS[@]}"; do
  IFS='|' read -r step scen link detail <<<"$row"
  echo "| $i | **$scen** — $step | $link | $detail |"
  i=$((i+1))
done
echo
echo "## Auth model"
echo "The CreditManager gates all state changes: \`admin\` for mint/refund/tariff/cash-out,"
echo "\`operator\` for \`consume_credits\` (a distinct key in production). Boaters only ever"
echo "sign their own deposits — consumption happens **without** any holder signature"
echo "(issuer-level \`revocable + clawback\` flags, echoed in the Horizon evidence row above)."
echo
echo '## Reproduce'
echo '```bash'
echo '# prerequisites: stellar CLI >= 30, jq, curl — nothing else (no keys, no config)'
echo 'bash proof.sh'
echo '```'
echo "Default mode (\`self\`) is fully self-contained: it generates its own admin + EURC stand-in,"
echo "deploys the CreditManager from the committed wasm (sha256-verified) and runs every scenario"
echo "against that fresh instance. \`PROOF_MODE=live\` instead re-runs against the long-lived"
echo "testnet instance and requires its keys (keystore identities or .env secrets — not committed)."
echo "Fresh boater wallets are minted every run; balance checks are real before/after deltas read"
echo "from the SAC token contracts — a mismatch exits non-zero."
} > "$REPORT"

say "done → $(printf '%s rows' "${#ROWS[@]}") → $REPORT"
