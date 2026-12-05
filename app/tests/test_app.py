import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))

import app as app_module  # noqa: E402


def client():
    app_module.app.config["TESTING"] = True
    return app_module.app.test_client()


def test_health_is_ok():
    response = client().get("/health")
    assert response.status_code == 200
    assert response.data == b"ok"


def test_index_reports_instance():
    body = client().get("/").get_json()
    assert body["service"] == "ha-demo-app"
    assert "instance_id" in body and "az" in body


def test_metrics_exposes_request_counter():
    c = client()
    c.get("/health")
    text = c.get("/metrics").data.decode()
    assert "http_requests_total" in text


def test_load_validates_input():
    assert client().get("/load?seconds=abc").status_code == 400


def test_db_reports_unavailable_without_config(monkeypatch):
    monkeypatch.delenv("DB_HOST", raising=False)
    monkeypatch.setattr(app_module.time, "sleep", lambda _s: None)
    assert client().get("/db").status_code == 503


def test_crash_can_be_disabled(monkeypatch):
    monkeypatch.setenv("ENABLE_CHAOS", "false")
    assert client().get("/crash").status_code == 404
