import { network } from "hardhat";
import { parseEther, keccak256, toBytes } from "viem";
import { writeFileSync, readFileSync, existsSync } from "node:fs";

// Usage:
//   npx hardhat run scripts/deploy.ts --network sepolia   (vault + minter)
//   npx hardhat run scripts/deploy.ts --network lasna     (reactive)
// Run sepolia first for the vault, then lasna, then sepolia again for the
// minter — or set VAULT_ADDRESS / REACTIVE_ADDRESS env vars to skip steps.
// Simplest: run this script three times with STEP=vault|reactive|minter.

const SEPOLIA_CHAIN_ID = 11155111n;
const SEPOLIA_CALLBACK_PROXY = "0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4";
const GOAL_REACHED_TOPIC0 = keccak256(
  toBytes("GoalReached(address,uint256,uint256)")
);

const STATE_FILE = "deployments.json";

function loadState(): Record<string, string> {
  if (existsSync(STATE_FILE)) {
    return JSON.parse(readFileSync(STATE_FILE, "utf8"));
  }
  return {};
}

function saveState(state: Record<string, string>) {
  writeFileSync(STATE_FILE, JSON.stringify(state, null, 2));
  console.log("saved", STATE_FILE, state);
}

async function main() {
  const step = process.env.STEP ?? "vault";
  const state = loadState();
  const { viem } = await network.connect();
  const publicClient = await viem.getPublicClient();
  const [deployer] = await viem.getWalletClients();
  console.log("step:", step, "deployer:", deployer.account.address);
  const balance = await publicClient.getBalance({
    address: deployer.account.address,
  });
  console.log("balance:", balance.toString());

  if (step === "vault") {
    const vault = await viem.deployContract("GoalVault");
    state.vault = vault.address;
    console.log("GoalVault:", vault.address);
  } else if (step === "reactive") {
    if (!state.vault) throw new Error("deploy vault first");
    const reactive = await viem.deployContract(
      "GoalKeeperReactive",
      [SEPOLIA_CHAIN_ID, state.vault as `0x${string}`, BigInt(GOAL_REACHED_TOPIC0), SEPOLIA_CHAIN_ID],
      { value: parseEther("0.5") } // fund with 0.5 lREACT for reactive txs
    );
    state.reactive = reactive.address;
    console.log("GoalKeeperReactive:", reactive.address);
  } else if (step === "minter") {
    if (!state.reactive) throw new Error("deploy reactive first");
    const minter = await viem.deployContract(
      "BadgeMinter",
      [SEPOLIA_CALLBACK_PROXY, state.reactive as `0x${string}`],
      { value: parseEther("0.01") } // fund callback execution
    );
    state.minter = minter.address;
    console.log("BadgeMinter:", minter.address);
  } else if (step === "wire") {
    if (!state.reactive || !state.minter) throw new Error("deploy reactive + minter first");
    const reactive = await viem.getContractAt(
      "GoalKeeperReactive",
      state.reactive as `0x${string}`
    );
    const hash = await reactive.write.setBadgeMinter([
      state.minter as `0x${string}`,
    ]);
    await publicClient.waitForTransactionReceipt({ hash });
    console.log("wired badgeMinter, tx:", hash);
  } else {
    throw new Error(`unknown STEP ${step}`);
  }
  saveState(state);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
