import { spawnSync } from "node:child_process";
if (!process.env.FMM_PEER_ROOT) {
  console.error("Set FMM_PEER_ROOT to the coordinated Macro Manager candidate checkout.");
  process.exit(1);
}
const result = spawnSync(process.platform === "win32" ? "busted.bat" : "busted",
  ["spec/compatibility_spec.lua"], { stdio: "inherit", shell: process.platform === "win32" });
if (result.error) console.error(result.error.message);
process.exit(result.status ?? 1);
