# MicroBE CreditManager — on-chain proof run

| Field | Value |
|---|---|
| Runtime | 2026-12-15 17:32 UTC |
| Network | `testnet` |
| Contract | `credit-manager` · wasm sha256 `ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f` (verifiable with `stellar contract info`) |
| Admin / operator | `GCYVN75VBYHB2QQHGIL66TLBTDY5ALSKF75ZAV4ERAZTP2AIL75URTXE` — every mutation signed by this account (see auth model below) |
| Proof marina | id `2` · borne `PB-PROOF-1` · issuer `GC2D344BG5YE2RS4AGJXN3YAPI6DILLNKG5B7B2KB4FOJLJHOQANSW6N` |
| Boaters | fresh testnet wallets minted for this run: `GBWW2ZFFSQOQZ344SRENT5TKGJEWPI3Q2CCJQIXBDWK3IDTKROBMKDOI` · `GCC4BHTIWEELOFU7AQZSCCAPR636BT2XVZ34SZ2Z7ANP7WRAGTLDYJ7Q` |

| # | Scenario | Proof (explorer) | On-chain assert |
|---|----------|------------------|-----------------|
| 1 | **setup** — bootstrap | [2933ae3c…](https://stellar.expert/explorer/testnet/tx/2933ae3cd3590f0bc53ff7acc313e6f9fdd60f509f1272507f91118027947751) | reusing dedicated proof marina 2 + borne PB-PROOF-1 (SACs PROOFW/E live, admin = contract) |
| 2 | **batch purchase + mint** — S1 batch_purchase | [c526db38…](https://stellar.expert/explorer/testnet/tx/c526db381535fbf830b105972fc7d2bef63da1c48f325472340a179d59864417) | 2 boaters paid 10.0 EUR each → minted 💧10.0 + ⚡5.0 each |
| 3 | **tariff update** — S1b set_tariff | [79ea25f5…](https://stellar.expert/explorer/testnet/tx/79ea25f5649dafa3bd2b70d59dce123d89028989689cb64380acb27ce44ad08e) | WATER tariff ×1.0 → ×2.0 |
| 4 | **tariff update** — S1c purchase @ new tariff | [e2e8a64f…](https://stellar.expert/explorer/testnet/tx/e2e8a64f0b1ebcb49c6a4eacdaa85e2d29f00c64e39973794fc3b74c49125992) | +5.0 EUR → 💧10.0 credits (×2 of the same EUR at the old rate — update provably applied) |
| 5 | **burn (consume)** — S4 consume_credits | [597434fb…](https://stellar.expert/explorer/testnet/tx/597434fb65b42ce826133482ebb5d63e8756f2cbae14f480601ad6040f976317) | borne PB-PROOF-1 burns 💧0.3 + ⚡0.1 from b1 — SAC clawback, NO boater signature needed |
| 6 | **clawback** — S4b Horizon trustline flags | https://stellar.expert/explorer/testnet/account/GBWW2ZFFSQOQZ344SRENT5TKGJEWPI3Q2CCJQIXBDWK3IDTKROBMKDOI | b1 PROOFW trustline — authorized=true · clawback_enabled=true (issuer-signed revoke+clawback authority) |
| 7 | **refund** — S5 refund_credits | [f1b2054a…](https://stellar.expert/explorer/testnet/tx/f1b2054a8312fb0edd8dc27fee5306d6be60d1417078852fddeb94a50a58bf67) | b2 returns 💧0.2 + ⚡0.1 → clawback + 0.3 EURC paid back at current tariff |

## Auth model
The CreditManager gates all state changes: `admin` for mint/refund/tariff/cash-out,
`operator` for `consume_credits` (a distinct key in production). Boaters only ever
sign their own deposits — consumption happens **without** any holder signature
(issuer-level `revocable + clawback` flags, echoed in the Horizon evidence row above).

## Reproduce
```bash
# pre-requisites: stellar CLI >= 30 (stellar network use testnet once), jq, curl
bash proof.sh
```
Fresh boater wallets + EURC are minted every run; the proof marina/borne is a dedicated
testnet instance isolated from the production demo. Balance checks are real before/after
deltas read from the SAC token contracts — a mismatch exits non-zero.
