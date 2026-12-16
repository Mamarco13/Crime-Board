# syntax=docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e
# =============================================================================
# OpenCrime — Frontend estático + proxy de mismo origen (Hito 4)
# Build context: frontend
# =============================================================================

FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime

LABEL org.opencontainers.image.title="open-crime-frontend" \
      org.opencontainers.image.description="SPA OpenCrime y proxy hacia los microservicios" \
      org.opencontainers.image.vendor="OpenCrime"

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html
COPY config.prod.js /usr/share/nginx/html/config.js

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD wget -q -O - http://127.0.0.1:8080/healthz >/dev/null || exit 1

STOPSIGNAL SIGQUIT
