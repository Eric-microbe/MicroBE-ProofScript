# MicroBE CreditManager — on-chain proof run

| Field | Value |
|---|---|
| Runtime | 2026-12-15 18:44 UTC |
| Network | `testnet` |
| Contract | `credit-manager` · wasm sha256 `ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f` (verifiable with `stellar contract info`) |
| Admin / operator | `GCYVN75VBYHB2QQHGIL66TLBTDY5ALSKF75ZAV4ERAZTP2AIL75URTXE` — every mutation signed by this account (see auth model below) |
| Proof marina | id `2` · borne `PB-PROOF-1` · issuer `GC2D344BG5YE2RS4AGJXN3YAPI6DILLNKG5B7B2KB4FOJLJHOQANSW6N` |
| Boaters | fresh testnet wallets minted for this run: `GCZ7Q4AEX2MZE3FBBNKEKRRHE2ST3F5YVRXVE3ONW6LRBS2RP3UR3JTW` · `GD5Y2BWDHEMJNQ3TKEL3CIFRTVFSXWT7BT26C7SZ2F3GQJN7QCAITUQA` |

| # | Scenario | Proof (explorer) | On-chain assert |
|---|----------|------------------|-----------------|
| 1 | **setup** — bootstrap | [f6dc6fd5…](https://stellar.expert/explorer/testnet/tx/f6dc6fd5b1289d41343bcff993c1673f600d5f6a7d4e9cffcd777816a33c938c) | reusing dedicated proof marina 2 + borne PB-PROOF-1 (SACs PROOFW/E live, admin = contract) |
| 2 | **batch purchase + mint** — S1 batch_purchase | [930916ba…](https://stellar.expert/explorer/testnet/tx/930916ba182adcfe8aecf3ade4dae279201ee1b6801f8c22efdcad6ea9ad8732) | 2 boaters paid 10.0 EUR each → minted 💧10.0 + ⚡5.0 each |
| 3 | **tariff update** — S1b set_tariff | [6c6e91a1…](https://stellar.expert/explorer/testnet/tx/6c6e91a149bd3199e195e8ca83c0e45ffc857950dfc5f0287281bbfca8e5da9f) | WATER tariff ×1.0 → ×2.0 |
| 4 | **tariff update** — S1c purchase @ new tariff | [0fd889d4…](https://stellar.expert/explorer/testnet/tx/0fd889d428d821d0639d3e068a23f74d01393bd6d9caaf4077df7ba5240f0594) | +5.0 EUR → 💧10.0 credits (×2 of the same EUR at the old rate — update provably applied) |
| 5 | **burn (consume)** — S4 consume_credits | [97d4db34…](https://stellar.expert/explorer/testnet/tx/97d4db349bf900c8fcdb7a6fbaa290e6844800312caa464c6e0bfec834434a49) | borne PB-PROOF-1 burns 💧0.3 + ⚡0.1 from b1 — SAC clawback, NO boater signature needed |
| 6 | **clawback** — S4b Horizon trustline flags | https://stellar.expert/explorer/testnet/account/GCZ7Q4AEX2MZE3FBBNKEKRRHE2ST3F5YVRXVE3ONW6LRBS2RP3UR3JTW | b1 PROOFW trustline — authorized=true · clawback_enabled=true (issuer-signed revoke+clawback authority) |
| 7 | **refund** — S5 refund_credits | [c8ef2aaf…](https://stellar.expert/explorer/testnet/tx/c8ef2aaf278a23da12ca3fb898728fc7ecd9fe76568e17f4fb2fd32e1fb988bd) | b2 returns 💧0.2 + ⚡0.1 → clawback + 0.3 EURC paid back at current tariff |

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
