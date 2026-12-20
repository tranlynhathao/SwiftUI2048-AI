// Web Worker that owns the AI and runs the search off the main thread. The page
// sends a board and gets back the move plus the engine's view of each direction.
// Requests are handled one at a time, in order.
import { Ai2048, type Analysis } from "./ai2048";

export type WorkerIn =
  | { type: "init"; depth: number }
  | { type: "setDepth"; depth: number }
  | { type: "analyze"; id: number; board: bigint };

export type WorkerOut =
  | { type: "ready" }
  | { type: "error"; message: string }
  | { type: "analysis"; id: number; board: bigint; depth: number; analysis: Analysis };

let ai: Ai2048 | null = null;
let handle = 0;
let depth = 1;

const ctx = self as unknown as Worker;
const post = (m: WorkerOut) => ctx.postMessage(m);

function create(d: number): boolean {
  if (!ai) return false;
  if (handle) ai.aiDestroy(handle);
  depth = d;
  handle = ai.aiCreate(d);
  return handle !== 0;
}

ctx.onmessage = async (e: MessageEvent<WorkerIn>) => {
  const msg = e.data;
  try {
    if (msg.type === "init") {
      ai = await Ai2048.load();
      if (!create(msg.depth)) throw new Error("not enough memory for the search table");
      post({ type: "ready" });
      return;
    }
    if (!ai) return;
    if (msg.type === "setDepth") {
      if (msg.depth !== depth && !create(msg.depth)) throw new Error("not enough memory for the search table");
      return;
    }
    if (msg.type === "analyze") {
      post({ type: "analysis", id: msg.id, board: msg.board, depth, analysis: ai.aiAnalyze(handle, msg.board) });
    }
  } catch (err) {
    post({ type: "error", message: err instanceof Error ? err.message : String(err) });
  }
};
