# MicroBE CreditManager — on-chain proof run

| Field | Value |
|---|---|
| Runtime | 2026-12-16 20:25 UTC |
| Network | `testnet` |
| Contract | `CD46IFWW55X4GGBRNSNIJF5M7Q33TWR22WIFGYQH2WA5D5V77Z2NWNYK` — freshly deployed this run from the committed wasm (sha256 `ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f`, same build as the live instance) |
| Admin / operator | `GBPNJVZ3KECZNRFFVU6BWMDA43LSDB5SK66PGHWB3RRDTRPASCIGSJWC` — every mutation signed by this account (see auth model below) |
| Proof marina | id `1` · borne `PB-PROOF-1` · issuer `GCCSZSH344VYR4GQNLEV2DWDTBPR6ROWFSX7YVZLDNMZPC57DY77EACH` |
| Boaters | fresh testnet wallets minted for this run: `GDPINYWEATUNASISAPCZAHLVJLRFTDMYI5H5XBRVO6D57TKVF6JXDNYV` · `GB5MGXYD42MNUR4URTFM2PPXYCSZQHXUASG6VUZ4W4D4J5H7LZCHV6ZO` |

Contract identity: this run deployed its own CreditManager from `contracts/credit_manager.wasm`
(sha256 `ad629f4f0d264538f6912068551e42cbe38c32e9542c49746b86561853a3659f` — bit-identical to the long-lived testnet instance of the production demo).
Verify independently: `shasum -a 256 contracts/credit_manager.wasm` vs `stellar contract info build CD46IFWW55X4GGBRNSNIJF5M7Q33TWR22WIFGYQH2WA5D5V77Z2NWNYK`.

| # | Scenario | Proof (explorer) | On-chain assert |
|---|----------|------------------|-----------------|
| 1 | **deploy** — bootstrap | https://stellar.expert/explorer/testnet/contract/CD46IFWW55X4GGBRNSNIJF5M7Q33TWR22WIFGYQH2WA5D5V77Z2NWNYK | CreditManager `CD46IFWW55X4GGBRNSNIJF5M7Q33TWR22WIFGYQH2WA5D5V77Z2NWNYK` deployed from the committed wasm (sha256 = live instance); fresh admin = operator; EURC stand-in wrapper `CBT7Z3WXSVO3NXNPH7CAU3UGAAS3PCQKA65XRNIG7DEI3UBC4ZTYWNP2`; funded 1000 EURC |
| 2 | **setup** — bootstrap | [876fa309…](https://stellar.expert/explorer/testnet/tx/876fa3095ff20c1d5ebafa3434aa2b8ad7d8b669cf307a6a97dfdb0632b4cbda) | marina 1 + SACs PROOFW/E (issuer GCCSZSH344VYR4GQNLEV2DWDTBPR6ROWFSX7YVZLDNMZPC57DY77EACH), admin handed to contract |
| 3 | **batch purchase + mint** — S1 batch_purchase | [7268c7aa…](https://stellar.expert/explorer/testnet/tx/7268c7aadce567a13561d38de26478a30b3a2265d4824e3a695d60d350952166) | 2 boaters paid 10.0 EUR each → minted 💧10.0 + ⚡5.0 each |
| 4 | **tariff update** — S1b set_tariff | [44bc1c1e…](https://stellar.expert/explorer/testnet/tx/44bc1c1e53b23d56221189d47cb11f48ec80e6ca590e68093fe01bab6037fd82) | WATER tariff ×1.0 → ×2.0 |
| 5 | **tariff update** — S1c purchase @ new tariff | [02285fd5…](https://stellar.expert/explorer/testnet/tx/02285fd5b5af6fe2dd67513e60cb864cd9a2c330bbb76a1a8e9598a71f15ee1f) | +5.0 EUR → 💧10.0 credits (×2 of the same EUR at the old rate — update provably applied) |
| 6 | **burn (consume)** — S4 consume_credits | [587b73f5…](https://stellar.expert/explorer/testnet/tx/587b73f5e746f0cbfde4760fc49b72ab59a75c6ec1902e32efb3ccec7366bba8) | borne PB-PROOF-1 burns 💧0.3 + ⚡0.1 from b1 — SAC clawback, NO boater signature needed |
| 7 | **clawback** — S4b Horizon trustline flags | https://stellar.expert/explorer/testnet/account/GDPINYWEATUNASISAPCZAHLVJLRFTDMYI5H5XBRVO6D57TKVF6JXDNYV | b1 PROOFW trustline — authorized=true · clawback_enabled=true (issuer-signed revoke+clawback authority) |
| 8 | **refund** — S5 refund_credits | [ae90d252…](https://stellar.expert/explorer/testnet/tx/ae90d252b9bb79d559c7b5a7d745a559db4943c9894efa54e9640013601b8638) | b2 returns 💧0.2 + ⚡0.1 → clawback + 0.3 EURC paid back at current tariff |

## Auth model
The CreditManager gates all state changes: `admin` for mint/refund/tariff/cash-out,
`operator` for `consume_credits` (a distinct key in production). Boaters only ever
sign their own deposits — consumption happens **without** any holder signature
(issuer-level `revocable + clawback` flags, echoed in the Horizon evidence row above).

## Reproduce
```bash
# prerequisites: stellar CLI >= 30, jq, curl — nothing else (no keys, no config)
bash proof.sh
```
Default mode (`self`) is fully self-contained: it generates its own admin + EURC stand-in,
deploys the CreditManager from the committed wasm (sha256-verified) and runs every scenario
against that fresh instance. `PROOF_MODE=live` instead re-runs against the long-lived
testnet instance and requires its keys (keystore identities or .env secrets — not committed).
Fresh boater wallets are minted every run; balance checks are real before/after deltas read
from the SAC token contracts — a mismatch exits non-zero.
