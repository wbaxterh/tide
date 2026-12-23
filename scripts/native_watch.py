"""Wire the generated debug host to a temporary loopback development session."""
from pathlib import Path
import os
import secrets
import subprocess

HERE = Path(__file__).resolve().parent


def serve(args, wasm, follow, launch):
    token = secrets.token_hex(32)
    with subprocess.Popen(["node", HERE / "native-watch.mjs", wasm], text=True,
                          env=dict(os.environ, TIDE_SESSION=token),
                          stdout=subprocess.PIPE, stdin=subprocess.PIPE) as host:
        reverse = None
        try:
            port = host.stdout.readline().strip()
            if not port.isdigit():
                raise SystemExit("tide: watch host failed. Use Node 22.14 or newer.")
            if args.target == "android":
                adb = ["adb", "-s", args.device] if args.device else ["adb"]
                port = subprocess.check_output([*adb, "reverse", "tcp:0", f"tcp:{port}"], text=True).strip()
                if not port.isdigit():
                    raise SystemExit("tide: adb did not allocate a reverse port")
                reverse = [*adb, "reverse", "--remove", f"tcp:{port}"]
            launch((port, token))
            print("Watching MoonBit sources. Ctrl+C to stop.", flush=True)
            follow(lambda: print("reload", file=host.stdin, flush=True))
        finally:
            host.terminate()
            if reverse:
                subprocess.run(reverse, check=False)


def install(project, session):
    port, token = session
    android = project.name == "android"
    if android:
        src = project / "app/src/main/java/com/hubersoftware/sudoku"
        manifest = project / "app/src/debug/AndroidManifest.xml"
        manifest.write_text(manifest.read_text().replace("<application",
            '<uses-permission android:name="android.permission.INTERNET" />\n    <application'))
        ext, start, exchange = "kt", "fun start() {", "private fun exchange(request: JSONObject) {"
    else:
        src = project / "Sources"
        ext, start = "swift", "func start() {"
        exchange = "private func exchange(_ request: [String: Any]) {"
    screen = src / f"TideScreen.{ext}"
    code = screen.read_text()
    # Keep the native patch interpreter. Only replace its synchronous core calls.
    markers = (start, "fun send(" if android else "func send(", exchange,
               'version = reply.getInt' if android else 'version = reply["version"]')
    if any(code.count(m) != 1 for m in markers):
        raise SystemExit("tide: unexpected TideScreen adapter")
    hooks = (HERE / f"starter/watch.{ext}.in").read_text()
    entry, receive = hooks.replace("{{port}}", port).replace("{{token}}", token).split("// exchange")
    code = code[:code.index(start)] + entry + code[code.index(markers[1]):]
    code = code[:code.index(exchange)] + receive.rstrip() + "\n        " + code[code.index(markers[3]):]
    screen.write_text(code if android else "import Network\nimport QuartzCore\n" + code)
