#!/usr/bin/env python3
"""Loopback stand-in for the sign-in service and the bot, for the recovery sign-in screens
(sets `recover`, `maclogin`). Made-up answers only; no real host is called.

Run: python3 recover_stub.py [port]   (default 8798, binds 127.0.0.1 only)
- POST .../auth/v1/methods          -> every way this build knows, recovery included
- POST .../auth/v1/password/sign-in -> an email starting "setup": 403 setup_required;
                                       any other: a pending authenticator code
- POST .../auth/v1/totp/sign-in     -> 400 code_refused (the wrong-code banner)
- anything else                     -> 404
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

METHODS = {"methods": ["passkey", "password", "password_reset", "account_recovery"]}
PENDING = {"pending": "p-look", "second_step": "totp", "expires_in": 300}


class Stub(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length)
        try:
            body = json.loads(raw or b"{}")
        except ValueError:
            body = {}
        if self.path.endswith("/auth/v1/methods"):
            self.reply(200, METHODS)
        elif self.path.endswith("/auth/v1/password/sign-in"):
            if str(body.get("email", "")).startswith("setup"):
                self.reply(403, {"error": "setup_required"})
            else:
                self.reply(200, PENDING)
        elif self.path.endswith("/auth/v1/totp/sign-in"):
            self.reply(400, {"error": "code_refused"})
        else:
            self.reply(404, {"error": "not_found"})

    def reply(self, status, answer):
        data = json.dumps(answer).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_GET = do_POST

    def log_message(self, fmt, *args):
        sys.stderr.write("stub %s %s\n" % (self.command, self.path))


port = int(sys.argv[1]) if len(sys.argv) > 1 else 8798
HTTPServer(("127.0.0.1", port), Stub).serve_forever()
