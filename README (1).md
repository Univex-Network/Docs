# Univex Wallet — Quantum-Resistant Architecture & Technical Verification

> Ready-to-upload GitHub documentation (`README.md`) with verified **Univex Network (Chain ID 7932)** contracts, honest cryptographic specification, Mermaid architecture diagrams, and live links.

---

## 1. Verified Contract Addresses (Univex Network · Chain ID `7932` / `0x1efc`)

| Asset / Contract | Address (CA) | Decimals | Verified Live Functions | Explorer Link |
| --- | --- | --- | --- | --- |
| **UVX** (Univex Token, ERC-20 + PQC) | `0x96856288Cd9392EF050925f826732FC9271Ef3cb` | `18` | `registerPQCKey(bytes32,uint8)` (`0x11f1885a`), `transferWithPQC(address,uint256,bytes)` (`0xdab30d96`) | [View UVX](https://explorer.univexnetwork.org/address/0x96856288Cd9392EF050925f826732FC9271Ef3cb) |
| **USDT** (Tether USD) | `0x912821108795f6944AF0D1e8eCb55dCC54165F90` | `6` | Standard ERC-20 (`transfer`, `approve`, `transferFrom`) | [View USDT](https://explorer.univexnetwork.org/address/0x912821108795f6944AF0D1e8eCb55dCC54165F90) |
| **USDC** (USD Coin) | `0x682643B7F4321aCcBD3310D9cE0060724f42dEf5` | `6` | Standard ERC-20 (pool liquidity currently pending `0/0`) | [View USDC](https://explorer.univexnetwork.org/address/0x682643B7F4321aCcBD3310D9cE0060724f42dEf5) |
| **Univex Liquidity DEX** | `0xe6aa528821f3dADe43D8a9332978C83f3f5F91d0` | AMM | `getReserves` (`0xd52bb6f4`), `getAmountOut` (`0x054d50d4`), `swap` (`0xfe029156`) | [View DEX](https://explorer.univexnetwork.org/address/0xe6aa528821f3dADe43D8a9332978C83f3f5F91d0) |

> **Transparency Note:** Legacy UVX contract `0x7a6f43...377f` is deprecated. Swaps call `0xe6aa...91d0.swap(4 args)` directly rather than wrapper `UnivexSwapHub` (`0xe925...6a07`), whose 6-arg ABI does not match the live DEX pool bytecode.

---

## 2. GitHub Repository & Source Code Layout

Replace the placeholder URL below with your public GitHub repository containing your Remix `.sol` contracts:

- **Repository URL:** `https://github.com/<YOUR-GITHUB-USERNAME>/<YOUR-REPO-NAME>`
- **Recommended folders:**
  - `/contracts/` — Remix `.sol` files for UVX (`0x9685...f3cb`) and DEX Pool (`0xe6aa...91d0`)
  - `src/utils/pqc.ts` — Agile PQC suite registry, dual-hash `pqc2s*` seals, ERC-4337 `verifyPQSignature` envelope encoder, FHE blinded amount commitments, ephemeral ECDH P-256 + SHA-512 KEX probe, and on-chain epoch key derivation
  - `src/utils/crypto.ts` — `AES-256-GCM` + `PBKDF2-HMAC-SHA-512` (210,000 iterations) + 256-bit salt + suite-bound AAD vault
  - `src/utils/backup.ts` — Encrypted `.txt` recovery backup generator/restorer
  - `src/utils/biometrics.ts` — Native Android `BiometricPrompt`, WebAuthn passkey, and device fallback
  - `src/utils/securityShield.ts` — Scam/phishing/punycode/IP guard, burn/CA send blocker, unlimited `approve()` and `eth_sign` protection
  - `src/services/web3.ts` — BIP-39 key generation, `eth_getCode` PQC bytecode detection, and `broadcastUvxTransferWithAutoRotatePqc()`

---

## 3. Quantum Wallet Architecture

**Univex Wallet** is a non-custodial, multi-chain EVM wallet built with a **6-layer hybrid quantum-resistant architecture**. Unlike standard wallets such as MetaMask—which rely exclusively on reusable `secp256k1` ECDSA keys—Univex Wallet protects all secrets at rest with **AES-256-GCM** (128-bit Grover post-quantum symmetric security margin), derived using **PBKDF2-HMAC-SHA-512 (210,000 iterations)**, a 256-bit random salt, and Authenticated Additional Data (AAD) bound to the active cryptographic agility suite (`ML-DSA-65`, `ML-DSA-87`, `SLH-DSA-256`, or `FN-DSA-1024`). Private keys and recovery phrases never leave the device.

On-chain, the wallet automatically inspects token bytecode via `eth_getCode` for `registerPQCKey(bytes32,uint8)` (`0x11f1885a`) and `transferWithPQC(address,uint256,bytes)` (`0xdab30d96`)—both **live** in the official UVX token (`0x96856288Cd9392EF050925f826732FC9271Ef3cb`). For every transfer epoch `n`, the wallet derives a fresh one-time secret `secret_n = keccak256("UNIVEX-ONCHAIN-PQC-SECRET-V1::" + privKey + "::" + contract + "::epoch:" + n)` solely in memory, publishes only its hash commitment `pubKeyHash_n = keccak256(secret_n)` via `registerPQCKey`, reveals `secret_n` once inside `transferWithPQC`, and immediately auto-rotates to `epoch n+1` (`nonce + 1`) so no secret is ever reused or saved to disk.

**Honest Cryptographic Scope:** Outer Layer-1 EVM transactions still use `secp256k1` ECDSA for consensus compatibility until native chain-level PQ signature precompiles are deployed. Around that outer envelope, Univex Wallet wraps transactions with dual-hash **SHA-512 + Keccak-256 Agile PQC Seals (`pqc2s*`)**, ERC-4337 compatible **`verifyPQSignature(uint8,bytes32,bytes32,bytes32,bytes32)`** (`0xdc0c22d3`) calldata envelopes tagged with NIST FIPS 204/205/FN-DSA suite codes, optional FHE-ready blinded amount commitments (`fhe1...`), HTTPS-only RPC enforcement, ephemeral `ECDH P-256 + SHA-512` key-exchange self-testing, and real-time Scam & Calldata Protection.

---

## 4. Architecture Diagrams (Mermaid)

### 4.1 6-Layer Quantum-Resistant Defense Stack

```mermaid
flowchart TB
  L1["Layer 1: On-Device Vault & Biometrics<br/>AES-256-GCM · PBKDF2-SHA512 (210k) · AAD · Android BiometricPrompt · FLAG_SECURE"]
  L2["Layer 2: TLS Transport & RPC Audit<br/>HTTPS-Only RPC Enforcement · Live chainId & Latency Verification"]
  L3["Layer 3: Dual-Hash Seal & Hybrid KEX Probe<br/>SHA-512 + Keccak-256 (pqc2s*) · Ephemeral ECDH P-256 + 256-bit KEM Entropy"]
  L4["Layer 4: Cryptographic Agility (ERC-4337 Ready)<br/>ML-DSA-65/87 (FIPS 204) · SLH-DSA-256 (FIPS 205) · FN-DSA-1024 · verifyPQSignature"]
  L5["Layer 5: On-Chain UVX Hash-Epoch Auto-Rotation (LIVE)<br/>registerPQCKey(0x11f1885a) · transferWithPQC(0xdab30d96) · Single-Use Secret"]
  L6["Layer 6: FHE Privacy & Scam/Calldata Guard<br/>Masked Balances · fhe1... Commitments · Phishing, Burn & Unlimited approve() Shield"]
  L1 --> L2 --> L3 --> L4 --> L5 --> L6
```

### 4.2 On-Chain One-Time PQC Key Rotation Flow

```mermaid
sequenceDiagram
  participant W as Univex Wallet (RAM)
  participant C as UVX Contract (0x9685...f3cb)
  W->>W: Derive secret_n = keccak256(privKey, CA, epoch:n)
  W->>W: Compute pubKeyHash_n = keccak256(secret_n)
  W->>C: registerPQCKey(pubKeyHash_n, algoId) [0x11f1885a]
  Note over W,C: Only hash commitment is stored on-chain
  W->>C: transferWithPQC(to, amount, secret_n) [0xdab30d96]
  C-->>W: Verify keccak256(secret_n) == committed hash & transfer
  W->>W: Mark epoch n spent · Derive epoch n+1
  W->>C: Auto-rotate: registerPQCKey(pubKeyHash_n+1, algoId) (nonce+1)
```

---

## 5. Univex Wallet vs. Standard Wallet (MetaMask)

| Feature | MetaMask (Standard) | Univex Wallet |
| --- | --- | --- |
| On-Chain PQC Transfer | None (static `secp256k1` only) | Auto-detected `registerPQCKey` + `transferWithPQC` on UVX |
| One-Time Key Rotation | Not supported | Automatic `epoch n → n+1` rotation per UVX PQC transfer |
| Vault Encryption | Standard password KDF | AES-256-GCM + PBKDF2-SHA512 (210k) + 256-bit salt + AAD |
| PQC Suite Agility | None | ML-DSA-65/87, SLH-DSA-256, FN-DSA-1024 + ERC-4337 envelope |
| FHE Privacy Commitments | None | Optional masked balances + `fhe1...` blinded amount commitments |
| Scam & Approval Guard | Basic | Built-in phishing/punycode/IP guard + Approve Revoke Manager |
| Android Biometrics | App-dependent | Native `BiometricPrompt` + polished passcode + `FLAG_SECURE` |
| Encrypted File Backup | Manual copy | Password-encrypted `.txt` backup (PBKDF2-SHA512 + AES-256-GCM) |
| Custom RPC Auto-Icons | Often missing | Automatic official icons for 350+ EVM chains by Chain ID |

---

## 6. Key Wallet Features

- **Multi-Chain EVM:** Univex Network (7932), VERY (4613), Ethereum, BSC, Polygon, Arbitrum, Base, Optimism, Avalanche, plus custom RPC manager with automatic real chain icons.
- **Direct DEX Swap & Cross-Chain:** Live `UVX ↔ USDT` swap on `0xe6aa...91d0` + cross-chain swaps via LI.FI.
- **Security & Privacy:** 6-layer PQC Center, Token Approval Revoke Manager, real-time Scam/Phishing Guard, FHE masked display, native Android Biometrics, and `FLAG_SECURE` screenshot blocking.
- **Payments & Utilities:** QR scanner, EIP-681 payment URIs, shareable PQC-stamped PNG receipts, WalletConnect, Discover dApps, live price alerts, and cross-network incoming deposit alerts.
- **Compliance:** Non-custodial architecture; no private keys, seed phrases, or PINs ever touch a backend server.

---

## 7. Live Links

- **Website:** https://univexnetwork.org
- **RPC URL:** https://rpc.univexnetwork.org
- **Chain ID:** `7932` (`0x1efc`) · Native Symbol: `UNIVEX`
- **Block Explorer:** https://explorer.univexnetwork.org
- **Price API:** https://explorer.univexnetwork.org/price_api.php
- **Faucet:** https://faucet.univexnetwork.org
- **Live Web Wallet Preview:** https://ais-pre-ryfh4wk7ql2jus42puccex-858816703461.asia-east1.run.app
- **Android Package ID:** `org.univexnetwork.univexwallet`
- **Privacy Policy:** https://api.univexnetwork.org/php-admin-panel/privacy/
- **Interactive HTML Docs (with SVG Diagrams):** `/quantum-docs/index.html`
