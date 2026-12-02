import type { AgentCursorEvent } from "@/lib/types";
import { appendAgentEvent } from "@/server/db/sqlite-store";

export type StreamPayload =
  | { type: "cursor"; event: AgentCursorEvent }
  | { type: "workspace_sync"; reason: string; postId?: string }
  | { type: "run_status"; runId: string; status: "running" | "paused" | "completed" | "failed"; note?: string };

type Listener = (payload: StreamPayload) => void;

interface RunControlState {
  paused: boolean;
  pendingDirective: string | null;
  targetAgentHandle: string | null;
  resumeResolvers: Array<() => void>;
}

const globalForBus = globalThis as unknown as {
  __callcutRunListeners?: Map<string, Set<Listener>>;
  __callcutRunControls?: Map<string, RunControlState>;
};

function getListenersMap(): Map<string, Set<Listener>> {
  if (!globalForBus.__callcutRunListeners) {
    globalForBus.__callcutRunListeners = new Map();
  }
  return globalForBus.__callcutRunListeners;
}

function getControlsMap(): Map<string, RunControlState> {
  if (!globalForBus.__callcutRunControls) {
    globalForBus.__callcutRunControls = new Map();
  }
  return globalForBus.__callcutRunControls;
}

export function subscribeToRun(runId: string, listener: Listener): () => void {
  const map = getListenersMap();
  let set = map.get(runId);
  if (!set) {
    set = new Set();
    map.set(runId, set);
  }
  set.add(listener);
  return () => {
    set?.delete(listener);
    if (set && set.size === 0) {
      map.delete(runId);
    }
  };
}

export function emitStreamPayload(runId: string, payload: StreamPayload): void {
  const listeners = getListenersMap().get(runId);
  if (!listeners) return;
  for (const fn of listeners) {
    try {
      fn(payload);
    } catch {
      // ignore disconnected stream listener
    }
  }
}

export function emitCursorEvent(event: AgentCursorEvent): AgentCursorEvent {
  const saved = appendAgentEvent(event);
  emitStreamPayload(event.runId, { type: "cursor", event: saved });
  return saved;
}

export function initRunControl(runId: string): void {
  getControlsMap().set(runId, {
    paused: false,
    pendingDirective: null,
    targetAgentHandle: null,
    resumeResolvers: [],
  });
}

export function interruptRun(
  runId: string,
  directive: string,
  targetAgentHandle?: string | null,
  pauseOnly = false
): void {
  const map = getControlsMap();
  const state = map.get(runId) || {
    paused: false,
    pendingDirective: null,
    targetAgentHandle: null,
    resumeResolvers: [],
  };
  state.pendingDirective = directive.trim() || null;
  state.targetAgentHandle = targetAgentHandle || null;
  state.paused = pauseOnly;
  map.set(runId, state);

  emitStreamPayload(runId, {
    type: "run_status",
    runId,
    status: pauseOnly ? "paused" : "running",
    note: directive,
  });

  if (!pauseOnly) {
    for (const resolve of state.resumeResolvers) resolve();
    state.resumeResolvers = [];
  }
}

export function resumeRun(runId: string): void {
  const state = getControlsMap().get(runId);
  if (!state) return;
  state.paused = false;
  for (const resolve of state.resumeResolvers) resolve();
  state.resumeResolvers = [];
  emitStreamPayload(runId, {
    type: "run_status",
    runId,
    status: "running",
    note: "Resumed by human director",
  });
}

export async function waitIfPausedAndConsumeDirective(
  runId: string
): Promise<{ directive: string | null; targetAgentHandle: string | null }> {
  const state = getControlsMap().get(runId);
  if (!state) return { directive: null, targetAgentHandle: null };

  if (state.paused) {
    await new Promise<void>((resolve) => {
      state.resumeResolvers.push(resolve);
    });
  }

  const directive = state.pendingDirective;
  const targetAgentHandle = state.targetAgentHandle;
  state.pendingDirective = null;
  state.targetAgentHandle = null;
  return { directive, targetAgentHandle };
}

export function cleanupRunControl(runId: string): void {
  getControlsMap().delete(runId);
}
