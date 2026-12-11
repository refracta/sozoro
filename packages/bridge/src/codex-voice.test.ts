import { EventEmitter } from "node:events";
import { describe, it, expect, vi } from "vitest";
import WebSocket from "ws";
import { CodexVoiceCalls } from "./codex-voice.js";
import type { CodexProcess } from "./codex-process.js";

function setup() {
  const phone = Object.assign(new EventEmitter(), { readyState: WebSocket.OPEN, send: vi.fn() });
  const proc = Object.assign(new EventEmitter(), {
    sessionId: "thread", startVoice: vi.fn().mockResolvedValue({}), stopVoice: vi.fn().mockResolvedValue({}),
  });
  return { phone, proc, ws: phone as unknown as WebSocket, codex: proc as unknown as CodexProcess };
}
describe("Codex voice ownership", () => {
  it("ignores stale and foreign hangups and releases a disconnected caller", async () => {
    const calls = new CodexVoiceCalls();
    const { ws, codex, proc, phone } = setup();
    await calls.start(ws, "session", "new", codex, "offer");
    calls.stop(ws, codex, "old");
    calls.stop(setup().ws, codex, "new");
    expect(proc.stopVoice).not.toHaveBeenCalled();
    phone.emit("close");
    await Promise.resolve();
    expect(proc.stopVoice).toHaveBeenCalledExactlyOnceWith("thread");
  });

  it("reserves the thread while start is pending after a disconnect", async () => {
    const calls = new CodexVoiceCalls();
    const { ws, codex, proc, phone } = setup();
    const accepted = Promise.withResolvers<void>();
    proc.startVoice.mockReturnValueOnce(accepted.promise);
    const first = calls.start(ws, "session", "first", codex, "offer");
    phone.emit("close");
    const other = setup();
    await calls.start(other.ws, "session", "second", codex, "offer");
    expect(JSON.parse(other.phone.send.mock.calls[0][0]).event).toBe("error");
    accepted.resolve();
    await first;
    expect(proc.stopVoice).toHaveBeenCalledTimes(1);
    await calls.start(other.ws, "session", "third", codex, "offer");
    expect(proc.startVoice).toHaveBeenCalledTimes(2);
  });
});
