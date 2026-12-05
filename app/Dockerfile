FROM python:3.12-slim AS base

ENV PYTHONUNBUFFERED=1 \
    PORT=3000

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .

# `docker build --target test .` runs the unit tests; the CI pipeline does this before building the image.
FROM base AS test
RUN pip install --no-cache-dir "pytest~=8.3"
COPY tests ./tests
RUN pytest -q tests

# The image that gets pushed (last stage = default build target).
FROM base AS runtime
RUN useradd --system --uid 10001 app
USER app
EXPOSE 3000

# exec: gunicorn becomes PID 1, so SIGTERM from /crash stops the container cleanly.
CMD ["sh", "-c", "exec gunicorn --bind 0.0.0.0:${PORT} --workers 1 --threads 8 --timeout 60 app:app"]
