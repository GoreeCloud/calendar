"""Fixed-upstream, same-origin CalDAV transport for the browser. No sessions."""
import http.client
import os
import re
import ssl
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit, unquote

UPSTREAM = urlsplit(os.environ.get("CALDAV_UPSTREAM", "https://radicale.goreecloud.com/"))
if UPSTREAM.scheme != "https" or not UPSTREAM.hostname or UPSTREAM.username or UPSTREAM.password or UPSTREAM.query or UPSTREAM.fragment or not UPSTREAM.path.endswith("/"):
    raise RuntimeError("CALDAV_UPSTREAM must be a fixed HTTPS base URL ending in /")
PUBLIC_ORIGIN = os.environ.get("PUBLIC_ORIGIN", "https://calendar.goreecloud.com")
if urlsplit(PUBLIC_ORIGIN).scheme != "https" or urlsplit(PUBLIC_ORIGIN).path:
    raise RuntimeError("PUBLIC_ORIGIN must be an HTTPS origin")
MAX_BODY = 1024 * 1024
MAX_RESPONSE = 8 * 1024 * 1024
ROOT = Path(os.environ.get("WEB_ROOT", "/app/web")).resolve()
METHODS = {"PROPFIND", "REPORT", "PUT", "DELETE"}
FORWARD = ("Authorization", "Content-Type", "Depth", "If-Match", "If-None-Match")


def target_path(path):
    if not path.startswith("/dav/") or "?" in path or "#" in path:
        raise ValueError("invalid path")
    relative = path[5:]
    decoded = unquote(relative)
    if any(c in decoded for c in ("\\", "%", "\x00", "\r", "\n")) or any(p in (".", "..") for p in decoded.split("/")) or "//" in decoded or decoded.startswith("/"):
        raise ValueError("invalid path")
    return UPSTREAM.path + relative


class Handler(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.0"
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT), **kwargs)
    def log_message(self, *args):
        pass
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
        super().end_headers()
    def reply(self, status, body=b"", headers=None):
        self.send_response(status)
        for k,v in (headers or {}).items():
            self.send_header(k,v)
        self.send_header("Content-Length",str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)
    def list_directory(self, path):
        self.reply(404)
        return None
    def do_GET(self):
        if self.path == "/healthz": return self.reply(200,b"ok",{"Content-Type":"text/plain"})
        if self.path.startswith("/dav"): return self.reply(405)
        return super().do_GET()
    def do_HEAD(self):
        if self.path.startswith("/dav"): return self.reply(405)
        return super().do_HEAD()
    def proxy(self):
        if self.command not in METHODS: return self.reply(405)
        try:
            target = target_path(self.path)
        except ValueError:
            return self.reply(400)
        if self.headers.get("Origin") not in (None, PUBLIC_ORIGIN) or self.headers.get("Sec-Fetch-Site") == "cross-site":
            return self.reply(403)
        auth = self.headers.get("Authorization", "")
        if not re.fullmatch(r"Basic [A-Za-z0-9+/]+={0,2}",auth) or len(auth)>4096:
            return self.reply(401)
        if self.headers.get("Transfer-Encoding"): return self.reply(400)
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            return self.reply(400)
        if length < 0 or length > MAX_BODY: return self.reply(413)
        if self.command in ("PUT","DELETE") and (not target.endswith(".ics") or not (self.headers.get("If-Match") or self.headers.get("If-None-Match") == "*")):
            return self.reply(428)
        if self.command == "DELETE" and not self.headers.get("If-Match"): return self.reply(428)
        if self.headers.get("Depth") not in (None, "0", "1"): return self.reply(400)
        self.connection.settimeout(25)
        connection = http.client.HTTPSConnection(UPSTREAM.hostname,UPSTREAM.port or 443,timeout=25,context=ssl.create_default_context())
        try:
            body = self.rfile.read(length)
            if len(body)!=length: return self.reply(400)
            if self.command in ("PROPFIND","REPORT") and re.search(br"<!\s*(DOCTYPE|ENTITY)",body,re.I): return self.reply(400)
            headers={k:self.headers[k] for k in FORWARD if k in self.headers}
            connection.request(self.command,target,body=body,headers=headers)
            upstream=connection.getresponse()
            if 300<=upstream.status<400: return self.reply(502)
            data=upstream.read(MAX_RESPONSE+1)
            if len(data)>MAX_RESPONSE: return self.reply(502)
            outgoing={k:v for k,v in upstream.getheaders() if k.lower() in ("content-type","etag","dav")}
            return self.reply(upstream.status,data,outgoing)
        except (OSError,http.client.HTTPException):
            return self.reply(502)
        finally:
            connection.close()
    do_PROPFIND=do_REPORT=do_PUT=do_DELETE=proxy

if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0",8080),Handler).serve_forever()
