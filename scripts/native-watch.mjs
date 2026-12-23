// T-04: one local development core, one native renderer. Never part of a release.
import { createServer } from "node:net";
import { createInterface } from "node:readline";
import { readFileSync } from "node:fs";
import { loadCore } from "../preview/tide-preview.js";

const load = () => loadCore(readFileSync(process.argv[2]));
let core = await load();
let client, generation = 0;
function frame(tree) {
  client?.write(JSON.stringify({ generation, ...tree }) + "\n");
}

const server = createServer(socket => {
  socket.on("error", () => socket.destroy());
  socket.on("close", () => { if (client === socket) client = null; });
  socket.setTimeout(5000, () => socket.destroy());
  socket.setNoDelay(true);
  const input = createInterface({ input: socket });
  input.on("error", () => socket.destroy());
  input.on("line", line => {
    try {
      if (client !== socket) {
        if (line !== process.env.TIDE_SESSION) return socket.destroy();
        client?.destroy();
        client = socket;
        socket.setTimeout(0);
        frame(JSON.parse(core.first_frame()));
        console.error("Native renderer connected");
        return;
      }
      const request = JSON.parse(line);
      // A fresh runtime starts at version zero. Never replay an old path into it.
      if (request.generation !== generation) return;
      if (request.displayed !== undefined) {
        console.error("Native frame", request.displayed);
        return;
      }
      delete request.generation;
      frame(JSON.parse(core.handle(JSON.stringify(request))));
    } catch (error) {
      console.error(error.message);
      socket.destroy();
    }
  });
});
server.listen(0, "127.0.0.1", () => console.log(server.address().port));

for await (const _ of createInterface({ input: process.stdin })) {
  try {
    const next = await load();
    if (!next.restore(core.snapshot())) throw Error("Incompatible model. Undo or restart.");
    const tree = JSON.parse(next.first_frame());
    core = next;
    generation++;
    frame(tree);
  } catch (error) {
    console.error("Keeping previous app:", error.message);
  }
}
client?.destroy();
server.close();
