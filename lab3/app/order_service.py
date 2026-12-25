import http.server
import json
import os
import urllib.request

USER_URL = os.getenv("USER_SERVICE_URL", "http://user-service:8082")


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            status, body = 200, {"status": "ok", "service": "order-service"}
        elif self.path == "/orders":
            try:
                with urllib.request.urlopen(f"{USER_URL}/users", timeout=3) as resp:
                    users = json.loads(resp.read().decode("utf-8"))
                status = 200
                body = {
                    "service": "order-service",
                    "orders": [
                        {"id": 101, "item": "Laptop", "user": users["users"][0]},
                        {"id": 102, "item": "Keyboard", "user": users["users"][1]},
                    ],
                }
            except Exception as exc:
                status, body = 502, {"error": str(exc)}
        else:
            status, body = 404, {"error": "Not found"}

        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, format, *args):
        return


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("0.0.0.0", 8081), Handler)
    print("order-service listening on :8081", flush=True)
    server.serve_forever()
