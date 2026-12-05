"""Small demo service for the HA lab.

/health   liveness only (used by the load balancer; does not touch the database)
/         who answered: instance id and availability zone
/db       writes a row to PostgreSQL (RDS) and returns the visit count
/cache    increments a counter in Redis (ElastiCache)
/load     burns every CPU for a few seconds (drives the Auto Scaling demo)
/crash    stops the container (chaos drill; the container restarts itself)
/metrics  Prometheus metrics
"""
import multiprocessing
import os
import signal
import threading
import time
import urllib.request

from flask import Flask, Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)

REQUESTS = Counter("http_requests_total", "HTTP requests", ["method", "path", "status"])
LATENCY = Histogram("http_request_duration_seconds", "Request latency in seconds", ["path"])

_burn_lock = threading.Lock()
_meta = {}
_db_password = None


@app.before_request
def _start_timer():
    g.start = time.perf_counter()


@app.after_request
def _record(response):
    path = request.url_rule.rule if request.url_rule else "unmatched"
    REQUESTS.labels(request.method, path, response.status_code).inc()
    LATENCY.labels(path).observe(time.perf_counter() - g.start)
    return response


def instance_meta():
    """Instance id and AZ from the metadata service (IMDSv2); 'local' when not on EC2."""
    if _meta:
        return _meta
    try:
        token_req = urllib.request.Request(
            "http://169.254.169.254/latest/api/token",
            method="PUT",
            headers={"X-aws-ec2-metadata-token-ttl-seconds": "60"},
        )
        token = urllib.request.urlopen(token_req, timeout=1).read().decode()

        def get(path):
            req = urllib.request.Request(
                "http://169.254.169.254/latest/meta-data/" + path,
                headers={"X-aws-ec2-metadata-token": token},
            )
            return urllib.request.urlopen(req, timeout=1).read().decode()

        _meta.update(instance_id=get("instance-id"), az=get("placement/availability-zone"))
    except Exception:
        _meta.update(instance_id="local", az="local")
    return _meta


def db_password():
    """DB_PASSWORD for local runs, otherwise the SecureString parameter in SSM (via the instance role)."""
    global _db_password
    if _db_password:
        return _db_password
    password = os.getenv("DB_PASSWORD")
    if not password:
        import boto3

        name = os.environ["SSM_DB_PASSWORD_PARAM"]
        password = boto3.client("ssm").get_parameter(Name=name, WithDecryption=True)["Parameter"]["Value"]
    _db_password = password
    return password


def db_connect():
    import psycopg2

    return psycopg2.connect(
        host=os.environ["DB_HOST"],
        dbname=os.environ["DB_NAME"],
        user=os.environ["DB_USER"],
        password=db_password(),
        connect_timeout=3,
    )


@app.route("/health")
def health():
    return "ok", 200


@app.route("/")
def index():
    meta = instance_meta()
    return jsonify(service="ha-demo-app", hostname=os.uname().nodename, **meta)


@app.route("/db")
def db():
    last_error = None
    # A few retries ride out the short blip of an RDS Multi-AZ failover.
    for attempt in range(3):
        try:
            conn = db_connect()
            try:
                with conn, conn.cursor() as cur:
                    cur.execute(
                        "CREATE TABLE IF NOT EXISTS visits "
                        "(id serial PRIMARY KEY, instance text, at timestamptz DEFAULT now())"
                    )
                    cur.execute("INSERT INTO visits (instance) VALUES (%s)", (instance_meta()["instance_id"],))
                    cur.execute("SELECT count(*) FROM visits")
                    count = cur.fetchone()[0]
            finally:
                conn.close()
            return jsonify(visits=count, attempts=attempt + 1, **instance_meta())
        except Exception as exc:  # noqa: BLE001 - report any failure to the caller
            last_error = exc
            time.sleep(1)
    return jsonify(error="database unavailable", detail=str(last_error)), 503


@app.route("/cache")
def cache():
    try:
        import redis

        client = redis.Redis(host=os.environ["REDIS_HOST"], socket_connect_timeout=2, socket_timeout=2)
        return jsonify(hits=client.incr("hits"), **instance_meta())
    except Exception as exc:  # noqa: BLE001
        return jsonify(error="cache unavailable", detail=str(exc)), 503


def _burn(seconds):
    end = time.time() + seconds
    while time.time() < end:
        pass


@app.route("/load")
def load():
    """Keep every CPU of this instance busy; one burn at a time per instance."""
    try:
        seconds = min(max(int(request.args.get("seconds", "10")), 1), 30)
    except ValueError:
        return jsonify(error="seconds must be an integer"), 400
    if not _burn_lock.acquire(blocking=False):
        return jsonify(status="busy"), 429
    try:
        cpus = os.cpu_count() or 1
        procs = [multiprocessing.Process(target=_burn, args=(seconds,)) for _ in range(cpus)]
        for p in procs:
            p.start()
        for p in procs:
            p.join()
    finally:
        _burn_lock.release()
    return jsonify(burned_seconds=seconds, cpus=cpus, **instance_meta())


@app.route("/crash")
def crash():
    if os.getenv("ENABLE_CHAOS", "true") != "true":
        return jsonify(error="chaos endpoints are disabled"), 404
    # Ask the gunicorn master (PID 1 in the container) to stop; Docker restarts the container.
    threading.Timer(0.5, lambda: os.kill(os.getppid(), signal.SIGTERM)).start()
    return jsonify(status="crashing"), 202


@app.route("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "3000")))
