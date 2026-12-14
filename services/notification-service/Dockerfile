# notification-service image
# Base pinned to Python 3.13 on Debian slim; change it only through a pull request.
FROM python:3.13-slim

# Python in containers: no .pyc files, logs go straight to stdout, no pip cache in the image
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

# Apply the latest Debian security fixes to the base image
RUN apt-get update \
 && apt-get upgrade -y \
 && rm -rf /var/lib/apt/lists/*

# Unprivileged user with a fixed UID, so Kubernetes can enforce runAsNonRoot
RUN useradd --create-home --uid 10001 --shell /usr/sbin/nologin app

WORKDIR /app

# Dependencies first: this layer is reused until requirements.txt changes
COPY requirements.txt .
RUN pip install --upgrade pip \
 && pip install -r requirements.txt && pip uninstall -y pip

# Application code only (tests, .env and the virtual environment are in .dockerignore)
COPY app ./app

# Version shown by GET /version; the pipeline passes the commit SHA
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}

USER 10001
EXPOSE 8004

# Exec form: uvicorn runs as PID 1 and receives SIGTERM directly, for a clean shutdown
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8004"]
