# Legacy Vault

**A dead man's switch for native QMS, built for QMS Testnet 2.**

Lock QMS in a vault, name a beneficiary, and check in every so often. If you go silent for longer than the
interval you chose, your beneficiary can claim the vault. Until that moment every coin is yours: you can top
up, withdraw, change who inherits, or close the vault whenever you like. There is no admin, no fee and no
upgrade key. The contract is the only thing in the middle.

> Testnet project. Funds have no real value and testnet state can be reset. The contract has not been
> professionally audited. Do not use it with real funds.

## Live deployment

| | |
| --- | --- |
| Network | QMS Testnet 2 (chain ID 19480) |
| Contract | [`0xBb4cd4FC7f9C4387A6681cAfa10d77EFA0b1EF69`](https://testnet.qmsscan.io/address/0xBb4cd4FC7f9C4387A6681cAfa10d77EFA0b1EF69) |

The web app in this repository is already pointed at this contract.

## Why this exists

Quantum computers threaten exactly the kind of long-lived value that people want to pass on: savings meant to
sit for years, held by keys that may someday be exposed. QMS is a layer 1 built for that world, with
post-quantum finality and full EVM compatibility. Inheritance is a natural first application: simple to
understand, valuable the moment it works, and dependent on a chain that stays secure for decades.

Legacy Vault shows that an ordinary Solidity contract deploys and behaves as expected on QMS, and gives the
community something people can try in under two minutes.

## How it works

1. **Create.** The owner opens a vault with a beneficiary, a check-in interval and an initial deposit.
2. **Check in.** The owner proves they are still around with one transaction. Deposits, withdrawals and
   setting changes also reset the clock.
3. **Claim.** Once `lastCheckIn + interval` has passed, the beneficiary can claim the full balance. A claimed
   vault is closed for good.

| Role | Can do |
| --- | --- |
| Owner | Check in, deposit, withdraw any amount at any time, change beneficiary, change interval |
| Beneficiary | Claim the full balance, but only after the owner has been silent past the interval |
| Anyone else | Nothing. They can read vault data, which is public on chain |

## Contract reference (`contracts/LegacyVault.sol`)

| Function | Description |
| --- | --- |
| `createVault(beneficiary, interval)` payable | Opens a vault. Any QMS sent is the first deposit. Returns the vault id |
| `checkIn(id)` | Resets the countdown |
| `deposit(id)` payable | Adds funds and resets the countdown |
| `withdraw(id, amount)` | Takes funds back and resets the countdown |
| `setBeneficiary(id, address)` | Changes who inherits |
| `setInterval(id, seconds)` | Changes the check-in window |
| `claim(id)` | Beneficiary collects the balance after expiry |
| `getVault(id)` | Returns owner, beneficiary, interval, last check-in, balance, expiry time and a `claimable` flag |
| `vaultsOfOwner(address)` / `vaultsOfBeneficiary(address)` | Lists vault ids |

Intervals must be between 1 minute and 5 years. The one-minute minimum is deliberate so the full flow can be
demonstrated on a testnet.

### Security notes

- Checks-effects-interactions ordering plus a reentrancy guard on every function that sends QMS.
- Custom errors instead of revert strings, so failures are cheap and precise.
- A beneficiary cannot be the zero address, the owner, or the contract itself.
- No admin keys, no proxy, no fees, no token approvals. The contract only ever holds native QMS.
- Keep your owner key safe. Whoever controls it controls the vault. Double-check the beneficiary address:
  a wrong address means the wrong person inherits.
- A beneficiary that cannot receive native QMS (for example a contract with no `receive` function) cannot
  claim. Use a normal wallet address.

## Tests

```bash
npm install
npm run build   # compile the contract with solc
npm test        # 14 contract tests on a local chain
npm run test:ui   # 10 end-to-end tests of the web app with a mock wallet
```

The contract suite covers the happy path, every permission check, the countdown reset, deposits, partial
withdrawals, double claims, input validation and a reentrancy attack against the vault.

## Deploy your own copy on QMS Testnet 2

You need a wallet (such as MetaMask) with a little testnet QMS from the
[faucet](https://faucet.testnet.qms.finance).

**Network settings**

| Setting | Value |
| --- | --- |
| Network name | QMS Testnet |
| RPC | `https://rpc.testnet.qms.finance` |
| Chain ID | 19480 |
| Currency | QMS |
| Explorer | <https://testnet.qmsscan.io> |

Check [docs.qms.finance](https://docs.qms.finance) in case these change after a reset.

**Using Remix (no tooling needed)**

1. Open <https://remix.ethereum.org> and create a file named `LegacyVault.sol`. Paste in the contract.
2. In the *Solidity compiler* tab choose a `0.8.28` (or newer) compiler and compile.
3. In *Deploy & run*, set **Environment** to *Injected Provider* and make sure your wallet is on QMS Testnet.
4. Click **Deploy** and confirm in your wallet.
5. Copy the deployed address and paste it into `CONTRACT` at the top of the script in `index.html`, or open the
   app with `?contract=0xYourAddress`. (This repository already points at the deployment above.)

## Run the app

The app is a single static page. Open `index.html` through any web server, or publish it with GitHub Pages
(*Settings, Pages, deploy from the `main` branch*). It uses `window.ethereum`, so any browser wallet works. The
page adds the QMS network to your wallet if it is not there yet.

```bash
python3 -m http.server 8000   # then open http://localhost:8000/?contract=0xYourAddress
```

## Project layout

```
contracts/LegacyVault.sol   the contract
index.html                  the web app (no build step)
ethers.umd.min.js           ethers v6 (MIT licensed), bundled so the app needs no CDN
scripts/build.js            compiles the contract
test/vault.test.js          contract tests
test/ui.test.js             web app tests
```

Companion project: [QMS Pulse](https://github.com/Yachtmask/qms-pulse), a live block dashboard for Testnet 2.

## Roadmap

- Owner and beneficiary as post-quantum smart accounts (ERC-4337) once they are available on QMS
- ERC-20 support (USDC and other tokens on QWAP)
- Several beneficiaries with percentage splits
- Optional reminder notifications before a check-in is due
- A professional audit before any mainnet use

## License

[MIT](LICENSE)
