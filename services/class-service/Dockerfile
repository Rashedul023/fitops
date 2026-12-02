# class-service image
# Base pinned to Node.js 24 LTS on Alpine; change it only through a pull request.
FROM node:24-alpine

# Apply the latest Alpine security fixes to the base image
RUN apk upgrade --no-cache

WORKDIR /app

# Production dependencies only, exactly as locked in package-lock.json
COPY package.json package-lock.json ./
RUN npm ci --omit=dev \
 && npm cache clean --force

# The service never needs a package manager at runtime: remove npm, npx, corepack and yarn
# (a smaller image and fewer packages for Trivy to flag)
RUN rm -rf /usr/local/lib/node_modules /opt/yarn-* \
      /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
      /usr/local/bin/yarn /usr/local/bin/yarnpkg

# Application code only (tests, .env and node_modules from the host are in .dockerignore)
COPY src ./src

# Same non-root user and UID as the Python images
RUN addgroup -S -g 10001 app \
 && adduser -S -D -H -u 10001 -G app -s /sbin/nologin app

# Version shown by GET /version; the pipeline passes the commit SHA
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} \
    NODE_ENV=production

USER 10001
EXPOSE 8003

# Exec form: node runs as PID 1 and receives SIGTERM directly; server.js shuts down cleanly
CMD ["node", "src/server.js"]
