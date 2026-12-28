FROM nginx:1.30-alpine

RUN apk add --no-cache jq yq-go

COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY docker/pages.jq /usr/share/closed-pages/pages.jq
# The official nginx image runs every executable script in this folder at start.
COPY --chmod=755 docker/generate-pages.sh /docker-entrypoint.d/40-generate-pages.sh

EXPOSE 80
HEALTHCHECK --interval=15s --timeout=3s --start-period=5s CMD wget -qO /dev/null http://127.0.0.1/healthz || exit 1
