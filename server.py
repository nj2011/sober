#!/usr/bin/env python3
"""
HTTP wrapper around the cf-solve CLI so the solver can run as a Render web service.

Endpoints:
  GET /health                -> {"status": "ok"}
  GET /turnstile?url=...     -> {"token": "..."}   (optional: &sitekey=... &action=... &cdata=... &proxy=...)
  GET /clearance?url=...     -> {"headers": {"cookie": "...", "user-agent": "..."}}

Render sets $PORT automatically.
"""
import http.server
import json
import os
import subprocess
import urllib.parse

BIN = os.environ.get("CF_SOLVE", "/usr/local/bin/cf-solve")
PORT = int(os.environ.get("PORT", "10000"))
TIMEOUT = int(os.environ.get("CF_SOLVE_TIMEOUT", "180"))


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        pass  # keep Render logs clean

    def _send(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _param(self, params, name):
        vals = params.get(name)
        return vals[0] if vals else None

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        params = urllib.parse.parse_qs(parsed.query)
        route = parsed.path.rstrip("/") or "/"

        if route in ("/", "/health"):
            return self._send(200, {"status": "ok", "solver": BIN})

        if route == "/turnstile":
            url = self._param(params, "url")
            if not url:
                return self._send(400, {"error": "url query param required"})
            cmd = [BIN, url, "--turnstile", "--json"]
            for flag, key in (("--sitekey", "sitekey"),
                              ("--action", "action"),
                              ("--cdata", "cdata"),
                              ("--proxy", "proxy")):
                val = self._param(params, key)
                if val:
                    cmd += [flag, val]
            return self._solve(cmd)

        if route == "/clearance":
            url = self._param(params, "url")
            if not url:
                return self._send(400, {"error": "url query param required"})
            cmd = [BIN, url, "--clearance", "--json"]
            proxy = self._param(params, "proxy")
            if proxy:
                cmd += ["--proxy", proxy]
            return self._solve(cmd)

        return self._send(404, {"error": "not found"})

    def _solve(self, cmd):
        try:
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=TIMEOUT)
        except subprocess.TimeoutExpired:
            return self._send(504, {"error": f"solver timed out after {TIMEOUT}s"})
        except Exception as e:
            return self._send(500, {"error": str(e)})

        out = proc.stdout.strip()
        # cf-solve prints a single JSON object with --json
        try:
            result = json.loads(out.splitlines()[-1]) if out else {}
        except Exception:
            result = {"raw": out}
        result["exit_code"] = proc.returncode
        if proc.returncode != 0 and "error" not in result:
            result["error"] = (proc.stderr or out)[:500] or f"exit {proc.returncode}"
        code = 200 if proc.returncode == 0 else 502
        return self._send(code, result)


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print(f"solver api listening on 0.0.0.0:{PORT} (binary: {BIN})")
    server.serve_forever()
