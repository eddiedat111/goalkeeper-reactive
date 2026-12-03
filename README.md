# GoalKeeper — Set It and Forget It

**Reactive Omni Buildathon · Track: Set It and Forget It**

GoalKeeper is a personal savings-goal automation that runs entirely
on-chain. You set a savings target and deposit ETH into a vault on Ethereum
Sepolia. The moment your balance reaches the target, a reactive contract on
Reactive Lasna notices — by itself — and triggers a callback that mints you
a soulbound achievement badge NFT on Ethereum Sepolia.

No bots. No keepers. No "claim" button. Set it, and forget it.

## How it works

```
Ethereum Sepolia                          Reactive Lasna                 Ethereum Sepolia
┌──────────────┐   GoalReached event     ┌───────────────────┐  callback  ┌──────────────┐
│  GoalVault   │ ───────────────────────▶│ GoalKeeperReactive│ ──────────▶│  BadgeMinter │
│ setGoal()    │                         │ subscribes to     │  via proxy │ mints ERC-721│
│ deposit()    │                         │ GoalReached       │            │ badge NFT    │
└──────────────┘                         └───────────────────┘            └──────────────┘
```

1. **GoalVault** (Ethereum Sepolia) — `setGoal(target)`, then `deposit()`.
   When `saved >= target` it emits `GoalReached(user, amount, target)`.
2. **GoalKeeperReactive** (Reactive Lasna) — subscribes to `GoalReached`
   from the vault via the Reactive system contract
   (`0x8888888888888888888888888888888888888888`). In `react()` it decodes
   the saver and amount, guards against replays by origin tx hash, and calls
   `requestCallbackV_1_0` targeting BadgeMinter.
3. **BadgeMinter** (Ethereum Sepolia) — receives the callback through the
   official callback proxy (`0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4`),
   verifies both the proxy (`onlyServiceProvider`) and the authorized
   reactive sender (`onlyCallbackSender`), then mints a soulbound ERC-721
   badge with the achievement recorded on-chain.

## Deployed contracts

| Contract | Network | Address |
|---|---|---|
| GoalVault | Ethereum Sepolia | [`0x2f30608005556e06fddf3ee303aed6365ba1cfaf`](https://sepolia.etherscan.io/address/0x2f30608005556e06fddf3ee303aed6365ba1cfaf) |
| GoalKeeperReactive | Reactive Lasna | [`0x65ae31c1b99fae2caaa4125c01a2319b1e0eb9a7`](https://lasna.reactscan.net/address/0x65ae31c1b99fae2caaa4125c01a2319b1e0eb9a7) |
| BadgeMinter | Ethereum Sepolia | [`0xadf094ba381e6755672ad9bc7ad7ec5449bfbaa6`](https://sepolia.etherscan.io/address/0xadf094ba381e6755672ad9bc7ad7ec5449bfbaa6) |

## Proof of the full loop (live run, 2026-12-03)

- `GoalReached` origin tx (Sepolia): [`0x1f25403286a8b9fc1840d6796ccd5dcbf4f74af7cf606b6e9e8eabe0a9a88096`](https://sepolia.etherscan.io/tx/0x1f25403286a8b9fc1840d6796ccd5dcbf4f74af7cf606b6e9e8eabe0a9a88096)
- `react()` tx (Lasna): [`0xaae69d5b4883bf974cba4d2714c4a8b9efdf8cce9325e42e5c4a4b53a8f0d8a8`](https://lasna.reactscan.net/tx/0xaae69d5b4883bf974cba4d2714c4a8b9efdf8cce9325e42e5c4a4b53a8f0d8a8)
- `BadgeAwarded` callback tx (Sepolia): [`0x83e32f728516d28dcc0aee5db225f4c51f28f3a38f672a71ca2e4ad3777d6c74`](https://sepolia.etherscan.io/tx/0x83e32f728516d28dcc0aee5db225f4c51f28f3a38f672a71ca2e4ad3777d6c74)

The badge landed in the saver's wallet ~1 minute after the goal deposit,
with no off-chain service involved.

## Run it yourself

```bash
npm install
cp .env.example .env   # set DEPLOYER_PRIVATE_KEY (testnet only)
npx hardhat compile
npx hardhat test

# fund the deployer with Sepolia ETH, then swap some for lREACT:
SWAP_ETH=0.1 npx hardhat run scripts/get-lreact.ts --network sepolia

STEP=vault    npx hardhat run scripts/deploy.ts --network sepolia
STEP=reactive npx hardhat run scripts/deploy.ts --network lasna
STEP=minter   npx hardhat run scripts/deploy.ts --network sepolia
STEP=wire     npx hardhat run scripts/deploy.ts --network lasna

npx hardhat run scripts/demo.ts --network sepolia
```

## Why Reactive?

Savings goals are the classic "set it and forget it" automation — but every
existing implementation needs an off-chain bot watching balances and a
server signing transactions. GoalKeeper removes the bot entirely: the
vault's own event is the trigger, Reactive Network is the watcher, and the
badge lands in your wallet without you lifting a finger after depositing.
