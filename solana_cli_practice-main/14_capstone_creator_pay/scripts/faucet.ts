/**
 * Localnet faucet for the web app: gives a wallet (e.g. the in-browser burner) SOL + KYC + tUSD.
 *   npx tsx scripts/faucet.ts <wallet> [tUSD amount, default 100]
 */
import * as anchor from "@coral-xyz/anchor";
import { Connection, Keypair, LAMPORTS_PER_SOL, PublicKey } from "@solana/web3.js";
import * as fs from "fs";
import * as os from "os";
import * as path from "path";
import { fundStable, pdas } from "./client";

async function main() {
  const [walletArg, amountArg = "100"] = process.argv.slice(2);
  if (!walletArg) throw new Error("usage: faucet.ts <wallet> [tUSD amount]");
  const wallet = new PublicKey(walletArg);
  const rpc = process.env.SOLANA_RPC_URL || "http://127.0.0.1:8899";
  const connection = new Connection(rpc, "confirmed");
  const admin = Keypair.fromSecretKey(Uint8Array.from(JSON.parse(fs.readFileSync(path.join(os.homedir(), ".config/solana/id.json"), "utf-8"))));
  const idl = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "target", "idl", "creator_pay.json"), "utf-8"));
  const program = new anchor.Program(idl, new anchor.AnchorProvider(connection, new anchor.Wallet(admin), {})) as anchor.Program<any>;
  const { stableMint } = (await program.account.platform.fetch(pdas(program.programId).platform)) as any;

  const sig = await connection.requestAirdrop(wallet, 2 * LAMPORTS_PER_SOL);
  await connection.confirmTransaction({ signature: sig, ...(await connection.getLatestBlockhash()) }, "confirmed");
  await fundStable(connection, admin, stableMint, wallet, BigInt(Math.round(Number(amountArg) * 1e6)));
  console.log(`✓ ${wallet.toBase58()}: +2 SOL, KYC approved, +${amountArg} tUSD`);
}

main().catch((e) => {
  console.error(e.message ?? e);
  process.exit(1);
});
