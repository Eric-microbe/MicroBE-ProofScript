# MicroBE — on-chain proof kit (CreditManager)

[![on-chain proof](https://github.com/MrPinut/MicroBE-proof/actions/workflows/proof.yml/badge.svg)](https://github.com/MrPinut/MicroBE-proof/actions/workflows/proof.yml)

Public, **zero-secret** evidence that the **CreditManager** contract works end to end.
This repo ships the **exact contract binary** (`contracts/credit_manager.wasm`, sha256
stamped in `bindings/credit_manager.rs` and asserted by the script), **generated client
bindings** (interface only, no private source) and **proof.sh** — a script that runs the
full marina lifecycle against Stellar **testnet**, asserts every expected on-chain effect,
and writes `REPORT.md` with explorer links for every transaction.

```bash
bash proof.sh    # needs only: stellar CLI >= 30, jq, curl — no keys, no setup
```

## How a run works (default `self` mode — no keys involved)

1. Generates its own throwaway admin + EURC stand-in (fresh funded testnet wallets).
2. Deploys the CreditManager **from the wasm committed in this repo** (sha256-verified:
   `ad629f4f…59f` — bit-identical to the long-lived testnet instance of the production
   demo), `initialize`s it, sets the operator, funds it 1000 EURC.
3. Sets up its dedicated proof marina + bollard (`PB-PROOF-1`), mints fresh boater
   wallets every run, then **re-runs the whole reviewer checklist against that contract**.

Nothing is shared with production state; nothing in this repo is a secret.
`PROOF_MODE=live` instead re-verifies the **long-lived** instance (operator mode — needs
its keys in the keystore or `.env`; not part of this repo). Testnet only.

## What it proves (review checklist coverage)

| Tier-1 requirement | Scenario in `proof.sh` | Evidence |
|---|---|---|
| **mint** | `batch_purchase` / `purchase_credits` — EURC paid into the contract, WATER/ELEC credits minted 1:1 with the configured tariff | balance deltas + tx link |
| **batch purchase** | `batch_purchase(..., ["G1","G2"], eur)` — two marina residents credited in one transaction | both balances + tx link |
| **tariff updates** | `set_tariff` then a purchase: same EUR → ×2 credits, proving the update is live on-chain | stored tariff read + minted-amount math |
| **burn** | `consume_credits` at the bollard — credits destroyed by the metered session | exact balance deltas + tx link |
| **clawback** | consumption happens **without any holder signature**; Horizon trustline flags of the boater show `is_authorized: true, is_clawback_enabled: true` | Horizon account JSON (linked) |
| **refund** | `refund_credits` — unused credits claw back and EURC is returned at the *current* tariff | credits + EURC deltas |

## How to read REPORT.md

Each run rewrites `REPORT.md` (self mode) with its fresh contract id, the sha256 of the
wasm it deployed, and one row per scenario — each row links to stellar.expert where the
**raw transaction is independently verifiable** (source accounts, invoked function,
amounts, effects). Asserts compare **real before/after balances** read from the SAC
token contracts; any mismatch exits non-zero and no report is written.

## Run it yourself

```bash
# prerequisites: stellar CLI >= 30 (https://stellar.org), jq, curl
bash proof.sh
```

- Works on a completely fresh machine: the script configures the network default itself.
- **CI**: every push + manual "Run workflow" executes the whole kit on a clean GitHub
  runner (pinned CLI 30.0.1) — a fresh contract + throwaway keys every run; the
  generated `REPORT.md` + raw logs are attached to the run page as an artifact.
  No secrets are configured on the repository at all.
- Generated identities (admin, EURC issuer, proof issuer, boaters) accumulate in the
  stellar keystore (`~/.config/stellar`) — cleanup with `stellar keys rm <name>`.
- `PROOF_MODE=live` resolves identities from the local **stellar keystore** first, then
  `.env` secrets (see `.env.example`, never committed). Testnet only.
- Raw CLI outputs of the last run are archived under `data/` (gitignored).

## Auth model (why a run needs an admin key at all)

The CreditManager gates all state changes:
`admin` → mint / batch / refund / tariffs / cash-out / borne registration,
`operator` → `consume_credits`. Boaters sign **only** their own EURC deposit.
Because the deployed contract is closed (no permissionless paths), any proof run must
be signed by an admin identity — in `self` mode it's a throwaway wallet minted by the
run itself, so **no real key is ever exposed**. The evidence is anchored to public
explorer links rather than asking anyone to trust the script.

## Contract interface

`bindings/credit_manager.rs` — generated with `stellar contract bindings rust`
from the deployed wasm (`sha256` stamped in the file, verifiable on-chain via
`stellar contract info`).
