# MicroBE — on-chain proof kit (CreditManager)

Public evidence that the deployed **CreditManager** testnet contract works end to end.
This repo ships **generated client bindings** (contract interface, no private source)
plus **proof.sh** — a script that drives the *live* testnet contract through the full
marina lifecycle, asserts every expected on-chain effect, and writes `REPORT.md`
with explorer links for every transaction.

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

`REPORT.md` is the output of the latest run. Each row links to testnet explorer
(stellar.expert) where the **raw transaction is independently verifiable** — source
accounts, invoked function, amounts and effects are all public. The asserts compare
**real before/after balances** read from the SAC token contracts; any mismatch exits
non-zero and no report is written.

## Run it yourself

```bash
# pre-requisites: stellar CLI >= 30 (stellar network use testnet once), jq, curl
bash proof.sh
```

- Fresh boater wallets are created every run (friendbot-funded) with authorized
  trustlines; TESTEURC is minted to them as the on-ramp stand-in.
- The script registers/uses its **own dedicated proof marina & bollard** (`PB-PROOF-1`)
  — it never touches any other marina's state.
- Identities resolve from the local **stellar keystore** first; set them via `.env`
  (see `.env.example`) when absent. Testnet only.
- Raw CLI outputs of the last run are archived under `data/` (gitignored).

## Auth model (why the admin key is needed)

The CreditManager gates all state changes:
`admin` → mint / batch / refund / tariffs / cash-out / borne registration,
`operator` → `consume_credits`. Boaters sign **only** their own EURC deposit.
Because the deployed contract is closed (no permissionless paths), the proof run
must be signed by the admin identity — which is why the evidence is anchored to
**public explorer links** rather than asking anyone to trust the script itself.

## Contract interface

`bindings/credit_manager.rs` — generated with `stellar contract bindings rust`
from the deployed wasm (`sha256` stamped in the file, verifiable on-chain via
`stellar contract info`).
