import http.server
import json
import os
import threading
import time
import urllib.request

ORDER_URL = os.getenv("ORDER_SERVICE_URL", "http://order-service:8081")
USER_URL = os.getenv("USER_SERVICE_URL", "http://user-service:8082")

LOCK = threading.Lock()
BUCKETS = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0]
REQUEST_COUNTS = {}
DURATION_BUCKETS = {}
DURATION_SUM = {}
DURATION_COUNT = {}


def record_metric(method, endpoint, status, duration):
    with LOCK:
        key = (method, endpoint, str(status))
        REQUEST_COUNTS[key] = REQUEST_COUNTS.get(key, 0) + 1
        DURATION_SUM[endpoint] = DURATION_SUM.get(endpoint, 0.0) + duration
        DURATION_COUNT[endpoint] = DURATION_COUNT.get(endpoint, 0) + 1
        if endpoint not in DURATION_BUCKETS:
            DURATION_BUCKETS[endpoint] = {b: 0 for b in BUCKETS}
        for b in BUCKETS:
            if duration <= b:
                DURATION_BUCKETS[endpoint][b] += 1


def render_metrics():
    lines = [
        "# HELP http_requests_total Total HTTP requests handled by api-gateway",
        "# TYPE http_requests_total counter",
    ]
    with LOCK:
        for (method, endpoint, status), val in sorted(REQUEST_COUNTS.items()):
            lines.append(
                f'http_requests_total{{method="{method}",endpoint="{endpoint}",status="{status}"}} {val}'
            )
        lines.extend([
            "# HELP http_request_duration_seconds HTTP request latency in seconds",
            "# TYPE http_request_duration_seconds histogram",
        ])
        for endpoint in sorted(DURATION_COUNT.keys()):
            for b in BUCKETS:
                lines.append(
                    f'http_request_duration_seconds_bucket{{endpoint="{endpoint}",le="{b}"}} {DURATION_BUCKETS[endpoint][b]}'
                )
            lines.append(
                f'http_request_duration_seconds_bucket{{endpoint="{endpoint}",le="+Inf"}} {DURATION_COUNT[endpoint]}'
            )
            lines.append(f'http_request_duration_seconds_sum{{endpoint="{endpoint}"}} {DURATION_SUM[endpoint]:.6f}')
            lines.append(f'http_request_duration_seconds_count{{endpoint="{endpoint}"}} {DURATION_COUNT[endpoint]}')
    return "\n".join(lines) + "\n"


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        start = time.time()
        status = 200
        body = {}

        if self.path == "/metrics":
            payload = render_metrics().encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; version=0.0.4")
            self.end_headers()
            self.wfile.write(payload)
            return

        try:
            if self.path == "/healthz":
                body = {"status": "ok", "service": "api-gateway"}
            elif self.path == "/api/orders":
                with urllib.request.urlopen(f"{ORDER_URL}/orders", timeout=3) as resp:
                    body = json.loads(resp.read().decode("utf-8"))
            elif self.path == "/api/users":
                with urllib.request.urlopen(f"{USER_URL}/users", timeout=3) as resp:
                    body = json.loads(resp.read().decode("utf-8"))
            elif self.path == "/api/error":
                status = 500
                body = {"error": "Simulated internal server error"}
            else:
                status = 404
                body = {"error": "Not found"}
        except Exception as exc:
            status = 502
            body = {"error": str(exc)}

        duration = time.time() - start
        record_metric("GET", self.path, status, duration)

        payload = json.dumps(body).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, format, *args):
        return


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer(("0.0.0.0", 8080), Handler)
    print("api-gateway listening on :8080", flush=True)
    server.serve_forever()
