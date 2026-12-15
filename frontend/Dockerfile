# frontend image: build the React app, then serve it with unprivileged nginx

# ---- build stage: produces the static files, then is thrown away ----
FROM node:24-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY index.html vite.config.js ./
COPY src ./src
# The pipeline passes the git SHA; /version.json shows which commit the frontend was built from
ARG APP_VERSION=dev
RUN npm run build \
 && printf '{"service":"frontend","version":"%s"}\n' "$APP_VERSION" > dist/version.json

# ---- runtime stage: nginx serves the files and routes /api to the services ----
# Official nginx image that runs as a non-root user (UID 101) and listens on port 8080
FROM nginxinc/nginx-unprivileged:mainline-alpine

# Apply the latest Alpine security fixes; drop the default site (replaced by our template)
USER root
RUN apk upgrade --no-cache \
 && rm -f /etc/nginx/conf.d/default.conf
USER 101

# Only the built files from the build stage: no Node.js, no source code, no node_modules
COPY --from=build /app/dist /usr/share/nginx/html

# At start, nginx turns this template into conf.d/default.conf, filling in the service URLs
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template

# Where each service is reached; defaults match the service names in Docker Compose and Kubernetes
ENV MEMBER_SERVICE_URL=http://member-service:8001 \
    MEMBERSHIP_SERVICE_URL=http://membership-service:8002 \
    CLASS_SERVICE_URL=http://class-service:8003 \
    NOTIFICATION_SERVICE_URL=http://notification-service:8004

EXPOSE 8080
