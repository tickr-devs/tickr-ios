#!/usr/bin/env python3
"""Loopback stand-in for the sign-in service, to reach the sign-in screen's second step in a
simulator build whose bot address points here. Made-up answers only; no real host is called.

Run: python3 signin-stub.py [port]   (default 8797, binds 127.0.0.1 only)
- POST .../auth/v1/methods          -> passkey and password served (the others stay disabled)
- POST .../auth/v1/password/sign-in -> a pending second step (authenticator code)
- POST .../auth/login (the allauth app API that tickr-ios main still uses) -> 401 with the second
  step pending, offering authenticator code, passkey and recovery code
- anything else                     -> 404
Type any email and password on the first screen to reach the code step.
"""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

ANSWERS = {
    "/auth/v1/methods": {"methods": ["passkey", "password"]},
    "/auth/v1/password/sign-in": {"pending": "p-look", "second_step": "totp", "expires_in": 300},
}


# allauth headless: a password accepted, the second step pending.
PENDING_SECOND_STEP = {
    "status": 401,
    "data": {"flows": [{"id": "login"}, {"id": "mfa_authenticate", "is_pending": True,
                                         "types": ["totp", "webauthn", "recovery_codes"]}]},
    "meta": {"is_authenticated": False, "session_token": "s-look"},
}


class Stub(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        self.rfile.read(length)
        if self.path.endswith("/auth/login"):
            self.reply(401, PENDING_SECOND_STEP)
            return
        answer = next((body for path, body in ANSWERS.items() if self.path.endswith(path)), None)
        self.reply(200 if answer is not None else 404, answer if answer is not None else {"error": "not_found"})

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


port = int(sys.argv[1]) if len(sys.argv) > 1 else 8797
HTTPServer(("127.0.0.1", port), Stub).serve_forever()
