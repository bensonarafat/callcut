import { listRunEvents } from "@/server/db/sqlite-store";
import { subscribeToRun, type StreamPayload } from "@/server/orchestrator/event-bus";

export const dynamic = "force-dynamic";

export async function GET(
  req: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id: runId } = await context.params;
  const url = new URL(req.url);
  const isReplay = url.searchParams.get("replay") === "1";

  const encoder = new TextEncoder();

  const stream = new ReadableStream<Uint8Array>({
    start(controller) {
      let closed = false;
      const send = (payload: StreamPayload | { type: "ping" }) => {
        if (closed) return;
        try {
          controller.enqueue(encoder.encode(`data: ${JSON.stringify(payload)}\n\n`));
        } catch {
          closed = true;
        }
      };

      const priorEvents = listRunEvents(runId);

      if (isReplay) {
        // Replay persisted run events at watchable speed
        void (async () => {
          for (const evt of priorEvents) {
            if (closed) break;
            send({ type: "cursor", event: evt });
            await new Promise((r) => setTimeout(r, 340));
          }
          send({ type: "run_status", runId, status: "completed", note: "Replay finished" });
          if (!closed) {
            closed = true;
            controller.close();
          }
        })();
        return;
      }

      // Send any events emitted before client connected
      for (const evt of priorEvents) {
        send({ type: "cursor", event: evt });
      }

      const unsubscribe = subscribeToRun(runId, (payload) => {
        send(payload);
        if (
          payload.type === "run_status" &&
          (payload.status === "completed" || payload.status === "failed")
        ) {
          setTimeout(() => {
            if (!closed) {
              closed = true;
              unsubscribe();
              try {
                controller.close();
              } catch {
                // ignore
              }
            }
          }, 250);
        }
      });

      const keepAlive = setInterval(() => {
        send({ type: "ping" });
      }, 15000);

      req.signal.addEventListener("abort", () => {
        closed = true;
        clearInterval(keepAlive);
        unsubscribe();
        try {
          controller.close();
        } catch {
          // ignore
        }
      });
    },
  });

  return new Response(stream, {
    headers: {
      "Content-Type": "text/event-stream",
      "Cache-Control": "no-cache, no-transform",
      Connection: "keep-alive",
    },
  });
}
