import { network } from "hardhat";
import { parseEther, formatEther } from "viem";

// Swap Ethereum Sepolia ETH for Lasna lREACT via the Reactive faucet:
// send ETH to the faucet contract (1 ETH = 100 lREACT, max 5 ETH per tx).
// Run: npx hardhat run scripts/get-lreact.ts --network sepolia
// Env: SWAP_ETH (default 0.1)

const FAUCET = "0x9b9BB25f1A81078C544C829c5EB7822d747Cf434" as const;
const faucetAbi = [
  {
    type: "function",
    name: "request",
    stateMutability: "payable",
    inputs: [{ name: "receiver", type: "address" }],
    outputs: [],
  },
] as const;

async function main() {
  const { viem } = await network.connect();
  const publicClient = await viem.getPublicClient();
  const [wallet] = await viem.getWalletClients();
  const amount = parseEther(process.env.SWAP_ETH ?? "0.1");
  const before = await publicClient.getBalance({
    address: wallet.account.address,
  });
  console.log(
    "wallet:",
    wallet.account.address,
    "Sepolia ETH:",
    formatEther(before)
  );
  console.log("swapping", formatEther(amount), "ETH -> lREACT via faucet...");
  const hash = await wallet.writeContract({
    address: FAUCET,
    abi: faucetAbi,
    functionName: "request",
    args: [wallet.account.address],
    value: amount,
  });
  const receipt = await publicClient.waitForTransactionReceipt({ hash });
  console.log("faucet tx:", hash, "status:", receipt.status);
  console.log("lREACT should arrive on Lasna shortly (check lasna.reactscan.net)");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
