import http.server
import json


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/healthz":
            status, body = 200, {"status": "ok", "service": "user-service"}
        elif self.path == "/users":
            status = 200
            body = {
                "service": "user-service",
                "users": [
                    {"id": 1, "name": "Nguyen Van A"},
                    {"id": 2, "name": "Tran Thi B"},
                ],
            }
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
    server = http.server.ThreadingHTTPServer(("0.0.0.0", 8082), Handler)
    print("user-service listening on :8082", flush=True)
    server.serve_forever()
