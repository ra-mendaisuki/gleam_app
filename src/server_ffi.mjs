// Minimal Node.js HTTP FFI backing `src/server.gleam`
import http from "node:http";
import fs from "node:fs";
import path from "node:path";

export function start_http_server(port, routeFn) {
  const rootDir = process.cwd();

  const server = http.createServer((req, res) => {
    const [status, contentType, relTarget] = routeFn(req.url || "/");
    if (status !== 200) {
      res.writeHead(status, { "Content-Type": contentType });
      res.end(relTarget);
      return;
    }

    const absPath = path.resolve(rootDir, relTarget);
    if (!absPath.startsWith(rootDir)) {
      res.writeHead(403, { "Content-Type": "text/plain; charset=utf-8" });
      res.end("Forbidden");
      return;
    }

    fs.readFile(absPath, (err, data) => {
      if (err) {
        res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
        res.end("Not Found: " + relTarget);
        return;
      }
      res.writeHead(200, {
        "Content-Type": contentType,
        "Cache-Control": "no-store",
      });
      res.end(data);
    });
  });

  server.listen(port, "127.0.0.1", () => {
    console.log(`Listening on http://localhost:${port}`);
  });
}
