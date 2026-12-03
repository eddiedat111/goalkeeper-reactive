import { describe, it } from "node:test";
import assert from "node:assert/strict";
import { network } from "hardhat";
import { parseEther } from "viem";

describe("GoalKeeper loop (local)", async () => {
  const { viem } = await network.connect();
  const publicClient = await viem.getPublicClient();
  const [deployer, saver, proxy] = await viem.getWalletClients();

  it("vault emits GoalReached when target is hit", async () => {
    const vault = await viem.deployContract("GoalVault");

    await vault.write.setGoal([parseEther("0.05")], { account: saver.account });
    await vault.write.deposit([], {
      account: saver.account,
      value: parseEther("0.03"),
    });
    let progress = await vault.read.progress([saver.account.address]);
    assert.equal(progress[2], false, "not reached yet");

    const hash = await vault.write.deposit([], {
      account: saver.account,
      value: parseEther("0.02"),
    });
    const receipt = await publicClient.waitForTransactionReceipt({ hash });
    progress = await vault.read.progress([saver.account.address]);
    assert.equal(progress[2], true, "goal reached");
    assert.ok(receipt.logs.length >= 2, "Deposited + GoalReached logs");
  });

  it("badge minter mints only via proxy + authorized reactive sender", async () => {
    const reactiveAddr = deployer.account.address; // stand-in reactive contract
    const minter = await viem.deployContract("BadgeMinter", [
      proxy.account.address,
      reactiveAddr,
    ]);

    // Direct call from a random account must revert (not the proxy).
    await assert.rejects(
      minter.write.awardBadge(
        [reactiveAddr, saver.account.address, parseEther("0.05")],
        { account: saver.account }
      )
    );

    // Call from the proxy with the authorized reactive sender mints.
    await minter.write.awardBadge(
      [reactiveAddr, saver.account.address, parseEther("0.05")],
      { account: proxy.account }
    );
    const balance = await minter.read.balanceOf([saver.account.address]);
    assert.equal(balance, 1n, "one badge minted");

    // Call from the proxy but wrong reactive sender must revert.
    await assert.rejects(
      minter.write.awardBadge(
        [saver.account.address, saver.account.address, parseEther("0.05")],
        { account: proxy.account }
      )
    );
  });
});
