import { homedir } from "node:os";
import { join } from "node:path";

export const accountServers = ["codex1", "codex2", "codex3"] as const;
export type AccountServer = typeof accountServers[number];

export function isAccountServer(value: unknown): value is AccountServer {
  return accountServers.some((id) => value === id);
}

// Opt-in on installations with these three local Codex daemon homes.
export function enabledAccountServers(): readonly AccountServer[] {
  return process.env.BRIDGE_CODEX_ACCOUNT_SERVERS === "1" ? accountServers : [];
}

export function accountSocketUrl(id: AccountServer): string {
  if (!enabledAccountServers().includes(id)) throw new Error("Codex account servers are disabled");
  const dir = id === "codex1" ? ".codex" : "." + id;
  const path = join(homedir(), dir, "app-server-control", "app-server-control.sock");
  return `ws+unix://${path}:/rpc`;
}
