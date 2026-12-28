#!/bin/sh
# Builds one static page per domain from the config file, before nginx starts.
# Never fails: with a missing or broken config, every domain gets the default page.

CONFIG="${CONFIG_FILE:-/config/sites.yaml}"
PAGES=/srv/pages
MAPS=/etc/nginx/closed-pages
WORK=$(mktemp -d)

log() { echo "closed-pages: $*"; }

if [ ! -f "$CONFIG" ]; then
    log "WARNING: $CONFIG not found, showing the default page everywhere"
    echo '{}' > "$WORK/config.json"
elif ! yq -o=json '.' "$CONFIG" > "$WORK/config.json" 2> "$WORK/error"; then
    log "WARNING: $CONFIG is not valid YAML, showing the default page everywhere"
    log "$(cat "$WORK/error")"
    echo '{}' > "$WORK/config.json"
fi

if ! jq -c -f /usr/share/closed-pages/pages.jq "$WORK/config.json" > "$WORK/pages" 2> "$WORK/error"; then
    log "WARNING: could not read $CONFIG, showing the default page everywhere"
    log "$(cat "$WORK/error")"
    echo '{}' | jq -c -f /usr/share/closed-pages/pages.jq > "$WORK/pages"
fi

jq -r 'select(.warn) | .warn' "$WORK/pages" | while IFS= read -r line; do log "WARNING: $line"; done

mkdir -p "$PAGES" "$MAPS"
rm -f "$PAGES"/*.html
# A domain listed twice keeps its last entry, so nginx never sees a duplicate.
jq -c -s 'map(select(.host)) | group_by(.host) | map(last)[]' "$WORK/pages" > "$WORK/unique"
while IFS= read -r entry; do
    host=$(printf '%s\n' "$entry" | jq -r .host)
    printf '%s\n' "$entry" | jq -r .html > "$PAGES/$host.html"
done < "$WORK/unique"

jq -r -s '
  "map $host $page {\n    default _default;",
  (.[] | select(.host != "_default") | "    \(.host) \(.host);"),
  "}\nmap $host $home_status {\n    default \(.[] | select(.host == "_default") | .status);",
  (.[] | select(.host != "_default") | "    \(.host) \(.status);"),
  "}"' "$WORK/unique" > "$MAPS/maps.conf"

log "ready: $(($(wc -l < "$WORK/unique") - 1)) domains with their own page"
rm -rf "$WORK"
