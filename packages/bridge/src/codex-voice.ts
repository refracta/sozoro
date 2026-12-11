import WebSocket from "ws";
import type { CodexProcess } from "./codex-process.js";

interface Call {
  owner: WebSocket;
  id: string;
  end: () => void;
}

/** Own one WebRTC negotiation per loaded thread, including during teardown. */
export class CodexVoiceCalls {
  private readonly calls = new Map<string, Call>();

  async start(owner: WebSocket, sessionId: string, callId: string, proc: CodexProcess, offer: string): Promise<void> {
    const thread = proc.sessionId;
    const send = (event: string, value?: string) => {
      if (owner.readyState === WebSocket.OPEN) {
        owner.send(JSON.stringify({ type: "codex_voice_event", sessionId, callId, event, value }));
      }
    };
    if (!thread || this.calls.has(thread)) {
      send("error", thread ? "This thread already has a voice call." : "The Codex thread is not ready.");
      return;
    }

    let stopRequested = false;
    let startAccepted = false;
    const cleanup = () => {
      if (this.calls.get(thread) !== call) return;
      this.calls.delete(thread);
      proc.off("voice", onVoice);
      proc.off("exit", onExit);
      owner.off("close", end);
    };
    const stop = async () => {
      try {
        await proc.stopVoice(thread);
        send("closed");
      } catch (error) {
        send("error", String(error));
      } finally {
        cleanup();
      }
    };
    const end = () => {
      if (stopRequested) return;
      stopRequested = true;
      if (startAccepted) void stop();
    };
    const onVoice = (event: string, value?: string) => {
      if (!stopRequested) send(event, value);
      if (event === "closed" || event === "error") cleanup();
    };
    const onExit = () => onVoice("error", "Codex disconnected.");
    const call = { owner, id: callId, end };
    this.calls.set(thread, call);
    proc.on("voice", onVoice);
    proc.once("exit", onExit);
    owner.once("close", end);
    try {
      await proc.startVoice(thread, offer);
      startAccepted = true;
      if (stopRequested && this.calls.get(thread) === call) await stop();
    } catch (error) {
      onVoice("error", error instanceof Error ? error.message : String(error));
    }
  }

  stop(owner: WebSocket, proc: CodexProcess, callId: string): void {
    const call = proc.sessionId && this.calls.get(proc.sessionId);
    if (call && call.owner === owner && call.id === callId) call.end();
  }
}
