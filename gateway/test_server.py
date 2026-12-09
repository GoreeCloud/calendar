import unittest
import http.client
import socket
import threading
from email.message import Message
import os
import subprocess
import sys
from unittest.mock import patch
from pathlib import Path

FIXTURE_CONFIG = {"CALDAV_UPSTREAM": "https://caldav.example/", "PUBLIC_ORIGIN": "https://calendar.example"}
with patch.dict(os.environ, FIXTURE_CONFIG):
    from server import target_path, valid_collection_mutation, is_event_collection_response, strong_etag, BoundedServer, Handler, unique_headers

class IndependentConfiguration(unittest.TestCase):
    def test_missing_and_invalid_config_denied(self):
        for overrides in ({"CALDAV_UPSTREAM": ""}, {"PUBLIC_ORIGIN": ""},
                          {"CALDAV_UPSTREAM": "http://caldav.example/"},
                          {"PUBLIC_ORIGIN": "https://calendar.example/path"}):
            env = dict(os.environ, **(FIXTURE_CONFIG | overrides))
            proc = subprocess.run([sys.executable, "-B", "-c", "import server"],
                                  cwd=Path(__file__).resolve().parent, env=env,
                                  capture_output=True, timeout=10)
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn(b"RuntimeError", proc.stderr)

    def test_explicit_independent_config(self):
        env = dict(os.environ, **FIXTURE_CONFIG)
        proc = subprocess.run([sys.executable, "-B", "-c",
                               "import server; assert server.UPSTREAM.hostname == 'caldav.example'; assert server.PUBLIC_ORIGIN == 'https://calendar.example'"],
                              cwd=Path(__file__).resolve().parent, env=env,
                              capture_output=True, timeout=10)
        self.assertEqual(proc.returncode, 0)


class Paths(unittest.TestCase):
    def test_valid(self):
        self.assertEqual(target_path("/dav/family/calendar/event.ics"),"/family/calendar/event.ics")
    def test_invalid(self):
        for p in ("/other", "/dav/../etc", "/dav/%2e%2e/etc", "/dav/%252e%252e/etc", "/dav//other", "/dav/a?b", "/dav/a%0a", "/dav/a%5cb"):
            with self.subTest(p=p),self.assertRaises(ValueError):
                target_path(p)

class CalendarMetadata(unittest.TestCase):
    create = b'<c:mkcalendar xmlns:c="urn:ietf:params:xml:ns:caldav" xmlns:d="DAV:"><d:set><d:prop><d:displayname>Family &amp; Friends</d:displayname><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>'
    rename = b'<d:propertyupdate xmlns:d="DAV:"><d:set><d:prop><d:displayname>Renamed</d:displayname></d:prop></d:set></d:propertyupdate>'
    path = "/user/gc-" + "a"*32 + "/"
    def test_create_and_rename(self):
        self.assertTrue(valid_collection_mutation("MKCALENDAR", self.path, self.create))
        self.assertTrue(valid_collection_mutation("PROPPATCH", "/user/existing/", self.rename))
    def test_scope_and_properties(self):
        for path in ("/user/", "/user/existing/item.ics", "/user/existing/sub/", "/user/existing/"):
            self.assertFalse(valid_collection_mutation("MKCALENDAR", path, self.create))
        self.assertFalse(valid_collection_mutation("PROPPATCH", "/user/", self.rename))
        self.assertFalse(valid_collection_mutation("PROPPATCH", "/user/existing/", self.rename.replace(b"displayname", b"resourcetype")))
        self.assertFalse(valid_collection_mutation("MKCALENDAR", self.path, self.create.replace(b"VEVENT",b"VTODO")))
        self.assertFalse(valid_collection_mutation("MKCALENDAR", self.path, b'<!DOCTYPE test>'+self.create))
        self.assertFalse(valid_collection_mutation("MKCALENDAR", self.path, self.create.decode().encode("utf-16")))

    def test_rename_preflight_requires_event_collection(self):
        good=b'<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"><d:response><d:propstat><d:prop><d:resourcetype><d:collection/><c:calendar/></d:resourcetype><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response></d:multistatus>'
        self.assertTrue(is_event_collection_response(good))
        self.assertFalse(is_event_collection_response(good.replace(b"VEVENT",b"VTODO")))
        self.assertFalse(is_event_collection_response(good.replace(b"<c:calendar/>",b"")))
        self.assertFalse(is_event_collection_response(good.replace(b"200 OK",b"403 Forbidden")))
    def test_strong_conditional_writes(self):
        self.assertTrue(strong_etag('"v1"'))
        for invalid in (None,'*','W/"v1"','"v1", "v2"','""'):
            self.assertFalse(strong_etag(invalid))

class GatewayHardening(unittest.TestCase):
    def test_duplicate_sensitive_headers(self):
        h=Message();h["Authorization"]="Basic fixture";h["Content-Length"]="2"
        self.assertTrue(unique_headers(h))
        h["Content-Length"]="9";self.assertFalse(unique_headers(h))
    def test_controls_and_bad_utf8(self):
        for path in ("/dav/a%09", "/dav/a%7f", "/dav/%ff"):
            with self.assertRaises(ValueError): target_path(path)
    def test_http_headers_and_cross_site(self):
        srv=BoundedServer(("127.0.0.1",0),Handler,max_connections=2)
        t=threading.Thread(target=srv.serve_forever,daemon=True);t.start()
        try:
            c=http.client.HTTPConnection("127.0.0.1",srv.server_port,timeout=3)
            c.request("GET","/healthz");r=c.getresponse()
            self.assertEqual(r.status,200);self.assertIn("frame-ancestors 'none'",r.getheader("Content-Security-Policy"));self.assertEqual(r.getheader("Cache-Control"),"no-store");r.read();c.close()
            c=http.client.HTTPConnection("127.0.0.1",srv.server_port,timeout=3)
            c.request("PROPFIND","/dav/",headers={"Sec-Fetch-Site":"same-site"});r=c.getresponse()
            self.assertEqual(r.status,403);r.read();c.close()
        finally:
            srv.shutdown();srv.server_close();t.join()
    def test_connection_cap_and_recovery(self):
        srv=BoundedServer(("127.0.0.1",0),Handler,max_connections=1)
        t=threading.Thread(target=srv.serve_forever,daemon=True);t.start()
        hold=socket.create_connection(("127.0.0.1",srv.server_port),timeout=3)
        try:
            # Wait for the worker slot to be taken by a partial request.
            import time
            for _ in range(100):
                if not srv.slots.acquire(blocking=False):break
                srv.slots.release();time.sleep(.01)
            else:self.fail("connection slot not occupied")
            c=http.client.HTTPConnection("127.0.0.1",srv.server_port,timeout=3);c.request("GET","/healthz");r=c.getresponse();self.assertEqual(r.status,503);r.read();c.close()
            hold.close()
            for _ in range(100):
                if srv.slots.acquire(blocking=False):srv.slots.release();break
                time.sleep(.01)
            else:self.fail("connection slot did not recover")
            c=http.client.HTTPConnection("127.0.0.1",srv.server_port,timeout=3);c.request("GET","/healthz");r=c.getresponse();self.assertEqual(r.status,200);r.read();c.close()
        finally:
            hold.close();srv.shutdown();srv.server_close();t.join()

if __name__ == "__main__":
    unittest.main()
