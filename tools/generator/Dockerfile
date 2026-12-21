# FitOps data generator: one small Python script, standard library only.
FROM python:3.12-alpine
ARG APP_VERSION=dev
ENV APP_VERSION=$APP_VERSION \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1
RUN apk upgrade --no-cache \
 && pip uninstall -y pip \
 && adduser -D -H -u 10001 app
WORKDIR /app
COPY generator.py .
USER 10001
ENTRYPOINT ["python", "/app/generator.py"]
