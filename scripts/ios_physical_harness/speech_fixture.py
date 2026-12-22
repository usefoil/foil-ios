"""Serve one static page on the local Wi-Fi interface and own one temporary Safari tab."""
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, HTTPServer
from ipaddress import IPv4Address
from pathlib import Path
from threading import Thread
import time

from .constants import WDA_DESTINATION_ID
from .speech import SAFARI, run, require
from .speech_hosts import SafariField


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/":
            self.send_error(404)
            return
        body = Path(__file__).with_name("speech.html").read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


@contextmanager
def fixture(phone):
    address = IPv4Address(run("ipconfig", "getifaddr", "en0").strip())
    require(address.is_private and not address.is_loopback, "private_wifi_required")
    with HTTPServer((str(address), 0), Fixture) as server:
        worker = Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            run("xcrun", "devicectl", "device", "process", "launch", "-d", WDA_DESTINATION_ID,
                "--payload-url", f"http://{address}:{server.server_port}/", SAFARI)
            page = SafariField(phone)
            deadline = time.monotonic() + 12
            while not phone.named("Clear test"):
                require(time.monotonic() < deadline, "fixture_load_timeout")
                time.sleep(.35)
            page.verify()
            try:
                yield
            finally:
                page.close_tab()
        finally:
            server.shutdown()
            worker.join()
