#!/bin/bash
# Builds the image and checks it with good, missing and broken configs.
cd "$(dirname "$0")" || exit 1
docker build -q -t closed-pages:test . > /dev/null || exit 1
TMP=$(mktemp -d); FAILED=0
cleanup() { docker rm -f cp-good cp-missing cp-broken cp-odd > /dev/null 2>&1; rm -rf "$TMP"; }
trap cleanup EXIT; docker rm -f cp-good cp-missing cp-broken cp-odd > /dev/null 2>&1

printf 'default:\n  headline: [unclosed\n' > "$TMP/broken.yaml"
cat > "$TMP/odd.yaml" <<'Y'
default: {headline: House default, colour: red}
Good.Example.com: {headline: "<script>alert(1)</script> & co", message: "one\n\ntwo", status: 418}
"bad host;}": {headline: nope}
text.example.com: just text
gone.example.com: {status: 410, theme: light, aliases: www.gone.example.com}
Y
start() { docker run -d --name "$1" -p "127.0.0.1:$2:80" ${3:+-v "$3:/config/sites.yaml:ro"} closed-pages:test > /dev/null; }
start cp-good 8088 "$PWD/sites.example.yaml"; start cp-missing 8089; start cp-broken 8090 "$TMP/broken.yaml"; start cp-odd 8091 "$TMP/odd.yaml"
for p in 8088 8089 8090 8091; do for _ in $(seq 1 40); do curl -sf "localhost:$p/healthz" > /dev/null && break; sleep 0.25; done; done

# check <port> <host> <path> <status> <text that must appear>
check() {
    body=$(curl -s -w '\n%{http_code}' -H "Host: $2" "localhost:$1$3"); code=${body##*$'\n'}
    if [ "$code" = "$4" ] && grep -qF -- "$5" <<< "$body"; then echo "ok    $2$3 -> $4"; else echo "FAIL  $2$3 -> $code, wanted $4 with: $5"; FAILED=1; fi
}
log_has() { if docker logs "$1" 2>&1 | grep -qF -- "$2"; then echo "ok    $1 logs: $2"; else echo "FAIL  $1 did not log: $2"; FAILED=1; fi; }

check 8088 old-project.example.com / 200 "Old Project"
check 8088 old-project.example.com /.env 404 "Sorry!"
check 8088 www.old-project.example.com / 200 "Old Project"
check 8088 shop.example.com / 503 "Închis temporar"
check 8088 shop.example.com /old/page 503 "<title>shop.example.com</title>"
check 8088 new-site.example.com / 200 "new-site.example.com is no longer being maintained."
check 8088 'odd_name.example.com' / 200 "This site is no longer"
check 8088 '<b>x' / 400 "Bad Request"
check 8089 any.example.com / 200 "This site is closed"
check 8090 any.example.com / 200 "This site is closed"
check 8091 good.example.com / 200 "&lt;script&gt;alert(1)&lt;/script&gt; &amp; co"
check 8091 good.example.com / 200 "<p>two</p>"
check 8091 text.example.com / 200 "House default"
check 8091 www.gone.example.com / 410 "background: #ffffff"
log_has cp-missing "not found"; log_has cp-broken "not valid YAML"
log_has cp-odd 'unknown setting "colour"'; log_has cp-odd "status must be"; log_has cp-odd "not a valid domain"; log_has cp-odd "text.example.com: not a list"
curl -sI -H 'Host: shop.example.com' localhost:8088/ | grep -qi '^retry-after: 3600' && echo "ok    503 pages send Retry-After" || { echo "FAIL  no Retry-After"; FAILED=1; }
docker logs cp-good 2>&1 | grep -q WARNING && { echo "FAIL  sites.example.yaml gives warnings"; docker logs cp-good 2>&1 | grep WARNING; FAILED=1; }

echo "load: 5000 requests, 100 at a time"
ab -q -n 5000 -c 100 -H 'Host: old-project.example.com' http://127.0.0.1:8088/ > "$TMP/ab" 2>&1
grep -E 'Complete requests|Failed requests|Non-2xx|Requests per second' "$TMP/ab"
grep -qE 'Complete requests: +5000' "$TMP/ab" && grep -qE 'Failed requests: +0' "$TMP/ab" && ! grep -q Non-2xx "$TMP/ab" || { echo "FAIL  load test"; FAILED=1; }
docker stats --no-stream --format 'memory: {{.MemUsage}}' cp-good
[ "$FAILED" = 0 ] && echo "ALL PASSED" || echo "SOME FAILED"; exit "$FAILED"
