"""Temporary web builds for live reload (T-17) and the local inspector (T-09)."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Condition, Thread
from time import monotonic, sleep

from prebuild import ROOT, SDK


def sources(app):
    # A small module on the local filesystem avoids scanning the entire checkout
    # across the Windows/WSL boundary on every incremental build.
    files = [ROOT / "moon.mod"]
    for folder in ((ROOT, app) if ROOT == SDK else (app,)):
        files.append(folder / "moon.pkg")
        files.extend(p for p in folder.glob("*.mbt") if not p.name.endswith("_test.mbt")
                     and not p.name.endswith("_wbtest.mbt"))
    return {p.relative_to(ROOT): p.stat().st_mtime_ns for p in files}


def serve(name, bundle, port, *, watch, inspect, native=None):
    app = ROOT / "examples" / name
    gallery = SDK / "examples/gallery/web"
    adapter = app / "web/web.mbt"
    template = (gallery / "web.mbt").read_text()
    starter = template.replace("@gallery.", "@starter.").replace("running gallery", "running app")
    if watch and (not adapter.is_file() or adapter.read_text() != (template if app == gallery.parent else starter)):
        sys.exit("tide: --watch supports the pure starter and Gallery adapters only")

    with TemporaryDirectory(prefix="tide-watch-") as tmp:
        work = Path(tmp)
        if SDK != ROOT:
            (work / ".mooncakes").symlink_to(ROOT / ".mooncakes", target_is_directory=True)
        target = app.relative_to(ROOT) / "web"
        web = work / target
        web.mkdir(parents=True)
        if watch:
            pkg = (adapter.parent / "moon.pkg").read_text()
            if app == gallery.parent:
                pkg = pkg.replace('examples/gallery"', 'examples/gallery" @starter')
            pkg = pkg.replace("import {", 'import {\n  "moonbitlang/core/json",', 1)
            code = (SDK / "scripts/starter/watch.mbt.in").read_text()
        else:
            # Preserve effects and nested packages such as Sudoku's rules.
            for child in app.iterdir():
                if child.is_dir() and child.name not in ("native", "web") and (child / "moon.pkg").exists():
                    shutil.copytree(child, web.parent / child.name)
            pkg = (adapter.parent / "moon.pkg").read_text()
            code = adapter.read_text()
        if inspect:
            if "@tide.Runtime::start(" not in code:
                sys.exit("tide: --inspect needs a standard web adapter")
            pkg = pkg.replace("import {", 'import {\n  "moonbitlang/core/debug",', 1)
            hooks = (SDK / "scripts/starter/inspect.mbt.in").read_text()
            code = hooks.replace("{{runtime}}", "runtime.val" if watch else "runtime") + "\n" + code.replace(
                "@tide.Runtime::start(", "observed(")
        (web / "moon.pkg").write_text(pkg)
        (web / "web.mbt").write_text(code)
        site = work / "_build/site"
        site.mkdir(parents=True)
        for file in ("tide-preview.js", "tide-preview.css", "devices.js"):
            shutil.copyfile(SDK / "preview" / file, site / file)
        shutil.copytree(SDK / "preview/fonts", site / "fonts")
        shutil.copytree(ROOT / "assets/images", site / "images")
        html = (SDK / "preview/index.html").read_text().replace('"tide-preview"', f'"{bundle}"')
        if watch:
            shutil.copyfile(SDK / "preview/watch.js", site / "watch.js")
            html = html.replace("</body>", '<script type="module" src="watch.js"></script></body>')
        if inspect:
            for file in ("inspector.js", "inspector.css"):
                shutil.copyfile(SDK / "preview" / file, site / file)
            html = html.replace("</head>", '<link rel="stylesheet" href="inspector.css"></head>')
            html = html.replace("window.tide = screen;", 'window.tide = screen; (await import("./inspector.js")).attach(screen);')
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
                if not watch or not self.path.startswith("/changes?"):
                    return super().do_GET()
                with changed:
                    changed.wait_for(lambda: self.path != f"/changes?{revision}", timeout=20)
                    current, message = revision, b"error" if error else b""
                self.send_response(200)
                self.send_header("X-Tide-Revision", str(current))
                self.send_header("Content-Type", "text/plain; charset=utf-8")
                self.end_headers()
                self.wfile.write(message)

        def follow(publish):
            while True:
                try:
                    files = sources(app)
                    if files != previous:
                        rebuild(files)
                        if not error:
                            publish()
                        elif native:
                            print("Watch build failed; keeping previous app.", flush=True)
                except FileNotFoundError as exc:
                    # Editors may unlink before renaming a replacement into place.
                    if exc.filename == "moon":
                        raise
                sleep(0.05)

        rebuild(sources(app))
        if error:
            sys.exit(1)
        if native:
            return native(site / "app.wasm", follow)
        with ThreadingHTTPServer(("127.0.0.1", port), partial(Handler, directory=str(site))) as server:
            print(f"http://127.0.0.1:{server.server_port}/  ({name}, Ctrl+C to stop)", flush=True)
            if not watch:
                return server.serve_forever()
            Thread(target=server.serve_forever, daemon=True).start()
            try:
                follow(lambda: None)
            finally:
                server.shutdown()
