# FitOps daily export image (#660684): PostgreSQL -> S3 raw + Databricks volume, then starts the job.
# Same base and hardening as the Python services: Debian security fixes, no pip, non-root user.
FROM python:3.13-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN apt-get update \
 && apt-get upgrade -y \
 && rm -rf /var/lib/apt/lists/*

RUN useradd --create-home --uid 10001 --shell /usr/sbin/nologin app

WORKDIR /app

COPY requirements.txt .
RUN pip install --upgrade pip \
 && pip install -r requirements.txt && pip uninstall -y pip

COPY exporter.py .

# Version written into every manifest; the pipeline passes the commit SHA
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}

USER 10001
ENTRYPOINT ["python", "/app/exporter.py"]
