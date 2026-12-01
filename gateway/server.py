"""Fixed-upstream, same-origin CalDAV transport for the browser. No sessions."""
import http.client
import os
import re
import ssl
import threading
import xml.etree.ElementTree as ET
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit, unquote

UPSTREAM = urlsplit(os.environ.get("CALDAV_UPSTREAM", "https://radicale.goreecloud.com/"))
if UPSTREAM.scheme != "https" or not UPSTREAM.hostname or UPSTREAM.username or UPSTREAM.password or UPSTREAM.query or UPSTREAM.fragment or not UPSTREAM.path.endswith("/"):
    raise RuntimeError("CALDAV_UPSTREAM must be a fixed HTTPS base URL ending in /")
PUBLIC_ORIGIN = os.environ.get("PUBLIC_ORIGIN", "https://calendar.goreecloud.com")
origin = urlsplit(PUBLIC_ORIGIN)
if origin.scheme != "https" or not origin.hostname or origin.username or origin.password or origin.path or origin.query or origin.fragment:
    raise RuntimeError("PUBLIC_ORIGIN must be an HTTPS origin")
MAX_BODY = 1024 * 1024
MAX_RESPONSE = 8 * 1024 * 1024
MAX_CONNECTIONS = 24
SOCKET_TIMEOUT = 15
ROOT = Path(os.environ.get("WEB_ROOT", "/app/web")).resolve()
METHODS = {"PROPFIND", "REPORT", "PUT", "DELETE", "MKCALENDAR", "PROPPATCH"}
FORWARD = ("Authorization", "Content-Type", "Depth", "If-Match", "If-None-Match")


def target_path(path):
    if not path.startswith("/dav/") or "?" in path or "#" in path:
        raise ValueError("invalid path")
    relative = path[5:]
    decoded = unquote(relative, errors="strict")
    if any(c in decoded for c in ("\\", "%")) or any(ord(c)<32 or ord(c)==127 for c in decoded) or any(p in (".", "..") for p in decoded.split("/")) or "//" in decoded or decoded.startswith("/"):
        raise ValueError("invalid path")
    return UPSTREAM.path + relative


DAV = "{DAV:}"
CAL = "{urn:ietf:params:xml:ns:caldav}"
def is_event_collection_response(body):
    try:
        if b"\x00" in body or re.search(br"<!\s*(DOCTYPE|ENTITY)",body,re.I):
            return False
        root = ET.fromstring(body.decode("utf-8"))
    except (UnicodeError, ET.ParseError):
        return False
    rows = root.findall(DAV+"response")
    if len(rows) != 1:
        return False
    for propstat in rows[0].findall(DAV+"propstat"):
        if not re.search(r"\s200(?:\s|$)",propstat.findtext(DAV+"status","")):
            continue
        prop = propstat.find(DAV+"prop")
        if prop is None or prop.find(DAV+"resourcetype/"+CAL+"calendar") is None:
            continue
        components = prop.find(CAL+"supported-calendar-component-set")
        return components is not None and any(c.get("name")=="VEVENT" for c in components.findall(CAL+"comp"))
    return False

def strong_etag(value):
    return value is not None and re.fullmatch(r'"[^"\x00-\x20\x7f]+"',value) is not None


def valid_collection_mutation(method, target, body):
    """Admit only VEVENT calendar creation and display-name metadata updates."""
    relative = unquote(target[len(UPSTREAM.path):])
    parts = relative.rstrip("/").split("/")
    if len(parts) != 2 or not target.endswith("/") or not all(parts) or parts[-1].endswith(".ics"):
        return False
    if method == "MKCALENDAR" and not re.fullmatch(r"gc-[a-f0-9]{32}", parts[-1]):
        return False
    if not body or len(body) > 4096 or re.search(br"<!\s*(DOCTYPE|ENTITY)", body, re.I):
        return False
    try:
        # Require UTF-8 text, preventing alternate encodings from bypassing the DTD guard.
        text = body.decode("utf-8")
        if "\x00" in text or re.search(r"<!\s*(DOCTYPE|ENTITY)", text, re.I):
            return False
        root = ET.fromstring(text)
    except (ET.ParseError, UnicodeError):
        return False
    expected = CAL + "mkcalendar" if method == "MKCALENDAR" else DAV + "propertyupdate"
    if root.tag != expected or root.attrib or len(root) != 1:
        return False
    setting = root[0]
    if setting.tag != DAV + "set" or setting.attrib or len(setting) != 1:
        return False
    prop = setting[0]
    if prop.tag != DAV + "prop" or prop.attrib:
        return False
    tags = [e.tag for e in prop]
    if tags != ([DAV + "displayname", CAL + "supported-calendar-component-set"] if method == "MKCALENDAR" else [DAV + "displayname"]):
        return False
    name = prop[0]
    if name.attrib or len(name) or not name.text or not 1 <= len(name.text.strip()) <= 120 or any(ord(c) < 32 for c in name.text):
        return False
    if method == "MKCALENDAR":
        cs = prop[1]
        if cs.attrib or len(cs) != 1 or cs[0].tag != CAL + "comp" or cs[0].attrib != {"name": "VEVENT"} or len(cs[0]):
            return False
    return True


class BoundedServer(ThreadingHTTPServer):
    """Cap open worker connections, including incomplete HTTP headers."""
    daemon_threads = True
    request_queue_size = 32
    def __init__(self, *args, max_connections=MAX_CONNECTIONS, **kwargs):
        self.slots = threading.BoundedSemaphore(max_connections)
        super().__init__(*args, **kwargs)
    def get_request(self):
        sock, addr = super().get_request()
        sock.settimeout(SOCKET_TIMEOUT)
        return sock, addr
    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            try:
                request.settimeout(0.25)
                request.sendall(b"HTTP/1.0 503 Service Unavailable\r\nContent-Length: 0\r\nRetry-After: 5\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n")
            except OSError:
                pass
            finally:
                self.shutdown_request(request)
            return
        try:
            super().process_request(request,client_address)
        except BaseException:
            self.slots.release()
            raise
    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request,client_address)
        finally:
            self.slots.release()
    def handle_error(self, request, client_address):
        # Never write request details, IP addresses or secrets to stderr.
        pass

def unique_headers(headers):
    return all(len(headers.get_all(name, [])) <= 1 for name in (
        "Authorization","Origin","Sec-Fetch-Site","Content-Length","Transfer-Encoding","Content-Type","Depth","If-Match","If-None-Match","Host"))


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
        self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self' blob: data:; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'; object-src 'none'; worker-src 'none'")
        self.send_header("Cross-Origin-Resource-Policy", "same-origin")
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
        if not unique_headers(self.headers): return self.reply(400)
        try:
            target = target_path(self.path)
        except (ValueError, UnicodeError):
            return self.reply(400)
        if self.headers.get("Origin") not in (None, PUBLIC_ORIGIN) or self.headers.get("Sec-Fetch-Site") not in (None, "same-origin", "none"):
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
        if self.command in ("PUT","DELETE"):
            parts=unquote(target[len(UPSTREAM.path):]).split("/")
            if len(parts)!=3 or not all(parts) or not target.endswith(".ics"):
                return self.reply(400)
            match=self.headers.get("If-Match")
            none=self.headers.get("If-None-Match")
            if self.command=="DELETE" and (not strong_etag(match) or none is not None):
                return self.reply(428)
            if self.command=="PUT" and not ((strong_etag(match) and none is None) or (match is None and none=="*")):
                return self.reply(428)
        if self.headers.get("Depth") not in (None, "0", "1"): return self.reply(400)
        self.connection.settimeout(SOCKET_TIMEOUT)
        connection = http.client.HTTPSConnection(UPSTREAM.hostname,UPSTREAM.port or 443,timeout=25,context=ssl.create_default_context())
        try:
            body = self.rfile.read(length)
            if len(body)!=length: return self.reply(400)
            if self.command in ("PROPFIND","REPORT","MKCALENDAR","PROPPATCH"):
                try:
                    xml=body.decode("utf-8")
                except UnicodeError:
                    return self.reply(400)
                if "\x00" in xml or re.search(r"<!\s*(DOCTYPE|ENTITY)",xml,re.I):
                    return self.reply(400)
            if self.command in ("MKCALENDAR", "PROPPATCH") and not valid_collection_mutation(self.command, target, body):
                return self.reply(400)
            if self.command == "MKCALENDAR" and self.headers.get("If-None-Match") != "*":
                return self.reply(428)
            headers={k:self.headers[k] for k in FORWARD if k in self.headers}
            if self.command=="PROPPATCH":
                # Do not allow display-name updates to address books or other collections.
                # Radicale still enforces permissions on both independent requests.
                preflight=b'<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"><d:prop><d:resourcetype/><c:supported-calendar-component-set/></d:prop></d:propfind>'
                connection.request("PROPFIND",target,body=preflight,headers={"Authorization":auth,"Depth":"0","Content-Type":"application/xml; charset=utf-8"})
                check=connection.getresponse()
                data=check.read(MAX_RESPONSE+1)
                connection.close()
                if check.status in (401,403):return self.reply(check.status)
                if check.status!=207 or len(data)>MAX_RESPONSE or not is_event_collection_response(data):
                    return self.reply(403)
                connection=http.client.HTTPSConnection(UPSTREAM.hostname,UPSTREAM.port or 443,timeout=25,context=ssl.create_default_context())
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
    do_PROPFIND=do_REPORT=do_PUT=do_DELETE=do_MKCALENDAR=do_PROPPATCH=proxy

if __name__ == "__main__":
    BoundedServer(("0.0.0.0",8080),Handler).serve_forever()
