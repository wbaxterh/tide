"""T-17: compile only the selected pure app and publish complete Wasm revisions."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Condition, Thread
from time import monotonic, sleep

ROOT = Path(__file__).resolve().parents[1]


def sources(app):
    # A small module on the local filesystem avoids scanning the entire checkout
    # across the Windows/WSL boundary on every incremental build.
    files = [ROOT / "moon.mod"]
    for folder in (ROOT, app):
        files.append(folder / "moon.pkg")
        files.extend(p for p in folder.glob("*.mbt") if not p.name.endswith("_test.mbt")
                     and not p.name.endswith("_wbtest.mbt"))
    return {p.relative_to(ROOT): p.stat().st_mtime_ns for p in files}


def serve(name, bundle, port):
    app = ROOT / "examples" / name
    gallery = ROOT / "examples/gallery/web"
    adapter = app / "web/web.mbt"
    template = (gallery / "web.mbt").read_text()
    starter = template.replace("@gallery.", "@starter.").replace("running gallery", "running app")
    if not adapter.is_file() or adapter.read_text() != (template if name == "gallery" else starter):
        sys.exit("tide: --watch supports the pure starter and gallery web adapters only")

    with TemporaryDirectory(prefix="tide-watch-") as tmp:
        work = Path(tmp)
        target = app.relative_to(ROOT) / "web"
        web = work / target
        web.mkdir(parents=True)
        pkg = (gallery / "moon.pkg").read_text().replace(
            'examples/gallery"', f'examples/{name}" @starter,\n  "moonbitlang/core/json"')
        (web / "moon.pkg").write_text(pkg)
        shutil.copyfile(ROOT / "scripts/starter/watch.mbt.in", web / "web.mbt")
        site = work / "_build/site"
        site.mkdir(parents=True)
        for file in ("tide-preview.js", "tide-preview.css", "watch.js"):
            shutil.copyfile(ROOT / "preview" / file, site / file)
        shutil.copytree(ROOT / "preview/fonts", site / "fonts")
        shutil.copytree(ROOT / "assets/images", site / "images")
        html = (ROOT / "preview/index.html").read_text().replace('"tide-preview"', f'"{bundle}"')
        html = html.replace("</body>", '<script type="module" src="watch.js"></script></body>')
        (site / "index.html").write_text(html)
        changed = Condition()
        revision = 0
        error = ""
        previous = {}

        def rebuild(files):
            nonlocal previous, revision, error
            start = monotonic()
            for path in previous.keys() - files.keys():
                (work / path).unlink(missing_ok=True)
            for path, stamp in files.items():
                if previous.get(path) != stamp:
                    shutil.copyfile(ROOT / path, work / path)
            previous = files
            result = subprocess.run(["moon", "build", target, "--target", "wasm-gc", "--release"],
                                    cwd=work, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            if not result.returncode:
                shutil.copyfile(work / "_build/wasm-gc/release/build" / target / "web.wasm",
                                site / "next.wasm")
                (site / "next.wasm").replace(site / "app.wasm")
            with changed:
                error = result.stdout if result.returncode else ""
                revision += 1
                changed.notify_all()
            print(error or f"Compiled {name} in {(monotonic() - start)*1000:.0f} ms", flush=True)

        class Handler(SimpleHTTPRequestHandler):
            def log_request(self, code="-", size="-"):
                if not self.path.startswith("/changes?"):
                    super().log_request(code, size)

            def end_headers(self):
                self.send_header("Cache-Control", "no-store")
                super().end_headers()

            def do_GET(self):
                if not self.path.startswith("/changes?"):
                    return super().do_GET()
                with changed:
                    changed.wait_for(lambda: self.path != f"/changes?{revision}", timeout=20)
                    current, message = revision, b"error" if error else b""
                self.send_response(200)
                self.send_header("X-Tide-Revision", str(current))
                self.send_header("Content-Type", "text/plain; charset=utf-8")
                self.end_headers()
                self.wfile.write(message)

        rebuild(sources(app))
        if error:
            sys.exit(1)
        with ThreadingHTTPServer(("127.0.0.1", port), partial(Handler, directory=str(site))) as server:
            Thread(target=server.serve_forever, daemon=True).start()
            print(f"http://127.0.0.1:{server.server_port}/  (watching {name})", flush=True)
            try:
                while True:
                    try:
                        files = sources(app)
                        if files != previous:
                            rebuild(files)
                    except FileNotFoundError as exc:
                        # Editors may unlink before renaming a replacement into place.
                        if exc.filename == "moon":
                            raise
                    sleep(0.05)
            finally:
                server.shutdown()
