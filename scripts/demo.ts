import { network } from "hardhat";
import { parseEther, formatEther } from "viem";
import { readFileSync } from "node:fs";

// End-to-end demo on Ethereum Sepolia:
//   set a 0.02 ETH goal, deposit in two steps, watch GoalReached fire.
// The badge mint then happens automatically via Reactive Lasna — poll the
// BadgeMinter for the BadgeAwarded event / badgeCount increase.

async function main() {
  const state = JSON.parse(readFileSync("deployments.json", "utf8"));
  const { viem } = await network.connect();
  const publicClient = await viem.getPublicClient();
  const [saver] = await viem.getWalletClients();
  const vault = await viem.getContractAt("GoalVault", state.vault);
  const minter = await viem.getContractAt("BadgeMinter", state.minter);

  const goal = parseEther("0.015");
  console.log("saver:", saver.account.address);
  console.log("setting goal:", formatEther(goal), "ETH");
  let hash = await vault.write.setGoal([goal]);
  await publicClient.waitForTransactionReceipt({ hash });
  console.log("setGoal tx:", hash);

  hash = await vault.write.deposit([], { value: parseEther("0.009") });
  await publicClient.waitForTransactionReceipt({ hash });
  console.log("deposit #1 tx:", hash);

  hash = await vault.write.deposit([], { value: parseEther("0.006") });
  const receipt = await publicClient.waitForTransactionReceipt({ hash });
  console.log("deposit #2 (goal reached) tx:", hash);
  console.log("logs in receipt:", receipt.logs.length);

  console.log("waiting for automatic badge mint via Reactive Network...");
  for (let i = 0; i < 30; i++) {
    const count = await minter.read.badgeCount([saver.account.address]);
    if (count > 0n) {
      console.log("BADGE MINTED! badgeCount =", count.toString());
      const achievement = await minter.read.achievements([1n]);
      console.log("achievement #1:", achievement);
      return;
    }
    await new Promise((r) => setTimeout(r, 10000));
    console.log(`  ...poll ${i + 1}/30, badgeCount = 0`);
  }
  console.log("badge not minted within 5 minutes — check Lasna explorer");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
