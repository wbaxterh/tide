"""P-05: loopback fixture for the reports demo. Restart to reset the sequence."""
import json
import threading
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


class Reports(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path in ("/coast.png", "/missing.png"):
            data = b"invalid" if self.path == "/missing.png" else (
                Path(__file__).with_name("coast.png").read_bytes())
            self.send_response(200)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Type", "image/png")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.wfile.write(data)
            return
        if self.path != "/reports":
            return self.send_error(404)
        if self.headers.get("Accept") != "application/json":
            return self.send_error(400)
        with self.server.lock:
            self.server.step += 1
            step = self.server.step
        if step == 4:
            # Leave time to cancel. Other requests can proceed independently.
            threading.Event().wait(25)
        rows = [
            {"beach": "Seal Beach", "swell": "2 to 3 ft"},
            {"beach": "Huntington Pier", "swell": "3 to 4 ft"},
            {"beach": "Newport", "swell": "1 to 2 ft"},
        ]
        body = json.dumps([] if step <= 2 else rows).encode()
        self.send_response(503 if step == 1 else 200)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Type", "application/json")
        self.send_header("Connection", "close")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 8765), Reports) as server:
        server.step = 0
        server.lock = threading.Lock()
        print("Serving sample reports on 127.0.0.1:8765", flush=True)
        server.serve_forever()
