"""The isolated iPhone host tests real HTTP image loads on this Mac only."""
from base64 import b64decode
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys
from urllib.parse import urlsplit

PIXEL = b64decode("R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==")


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        port = self.server.server_port
        if self.headers.get("Host") not in {f"localhost:{port}", f"127.0.0.1:{port}"}:
            self.send_error(400)
            return
        path = urlsplit(self.path).path
        if path in {"/off", "/on", "/same", "/again"}:
            content_type = "text/html; charset=utf-8"
            body = (
                f'<!doctype html><meta charset="utf-8"><h1 id="page">{path[1:]}</h1>'
                f'<img id="local" src="/image.gif?local{path}">'
                f'<img id="remote" src="http://127.0.0.1:{port}/image.gif?remote{path}">'
            ).encode("ascii")
        elif path == "/image.gif":
            content_type, body = "image/gif", PIXEL
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Security-Policy", f"default-src 'none'; img-src 'self' http://127.0.0.1:{port}")
        self.send_header("Content-Type", content_type)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
        Path(sys.argv[1]).write_text(str(server.server_port), encoding="ascii")
        server.serve_forever()

