#!/usr/bin/env bash
# Diagnose SearXNG on the host: container state, recent logs, health
# endpoint, HTML UI, recoll reachability, and the JSON API end-to-end.
# Run as the user that runs Coolify (docker access required):
#   ./offline-library/searxng/check.sh [query]
#
# The image has no curl, so all in-container probes use its venv python.
#
# Limiter header requirements (verified against 2027.1.1-d2cb973ba source,
# searx/limiter.py filter_request):
#   - /healthz is exempt from every check.
#   - Every request: User-Agent must not look like a bot (curl/wget/...
#     -> 429, searx/botdetection/http_user_agent.py).
#   - /search only: additionally needs
#       Accept:            must contain text/html   (http_accept.py)
#       Accept-Encoding:   must contain gzip or deflate (http_accept_encoding.py)
#       Accept-Language:   must be present and non-blank (http_accept_language.py)
#       Sec-Fetch-Mode: navigate                    (http_sec_fetch.py; the
#         check is active because server.base_url is https://, which makes
#         request.is_secure true even for plain-HTTP internal traffic.
#         Without it /search answers 302 -> /)
#       ip_limit budgets: 15 req/20s burst, 150/600s long-term, and only
#         4 req/hour/IP for non-html formats (API_MAX in ip_limit.py).
#   - An IP on botdetection.ip_lists.pass_ip bypasses ALL of the above
#     (searx/limiter.py filter_request returns before the checks).
# The probes below therefore send the full browser-like header set.
set -uo pipefail

QUERY="${1:-zebra}"
PY=/usr/local/searxng/.venv/bin/python

# Coolify may rename the container (it runs its own compose project),
# so discover it by image, then by name fragment. Fall back to the
# name declared in docker-compose.yml.
C=$(docker ps -a --filter "ancestor=searxng/searxng:2027.1.1-d2cb973ba" \
      --format '{{.Names}}' | head -n 1)
[ -n "$C" ] || C=$(docker ps -a --format '{{.Names}}' | grep -i searxng | head -n 1)
[ -n "$C" ] || C=offline-library-searxng
echo "using container: $C"

echo "== container =="
docker ps -a --filter "name=^${C}$" --format '{{.Names}} {{.Status}} {{.Image}}' \
  || echo "container ${C} not found"
if ! docker container inspect "$C" >/dev/null 2>&1; then
  echo
  echo "== all containers (find the SearXNG one, if any) =="
  docker ps -a --format '{{.Names}}\t{{.Status}}\t{{.Image}}'
  echo
  echo "== searxng image present? =="
  docker images --format '{{.Repository}}:{{.Tag}}' | grep -i searxng \
    || echo "no searxng image — pull/deploy never completed (check Coolify deployment logs)"
  echo
  echo "== library network? =="
  docker network ls --format '{{.Name}}' | grep -x library \
    || echo "no 'library' network — create it first: docker network create --attachable --driver bridge library"
  exit 1
fi

echo
echo "== last 40 log lines =="
docker logs "$C" --tail 40 2>&1 || true

echo
echo "== in-container probes (healthz / HTML UI / recoll / JSON API) =="
docker exec -i "$C" "$PY" - "$QUERY" <<'EOF'
import gzip
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

query = sys.argv[1] if len(sys.argv) > 1 else 'zebra'
UA = 'Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0'
ACCEPT = 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
# Full header set required by the /search bot filters (see header comment).
BROWSER_HEADERS = {
    'User-Agent': UA,
    'Accept': ACCEPT,
    'Accept-Encoding': 'gzip',
    'Accept-Language': 'en-US,en;q=0.5',
    'Sec-Fetch-Mode': 'navigate',
    'Sec-Fetch-Site': 'none',
    'Sec-Fetch-Dest': 'document',
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None  # surface 302s instead of following them


opener = urllib.request.build_opener(NoRedirect)


def probe(label, url, headers=None, timeout=15):
    req = urllib.request.Request(url, headers=headers or dict(BROWSER_HEADERS))
    t0 = time.time()
    try:
        r = opener.open(req, timeout=timeout)
        body = r.read()
        if (r.headers.get('Content-Encoding') or '') == 'gzip':
            body = gzip.decompress(body)
        print(f'{label}: HTTP {r.status} in {time.time() - t0:.2f}s, {len(body)} bytes')
        return r.status, body
    except urllib.error.HTTPError as e:
        snippet = e.read()[:200].decode('utf-8', 'replace')
        print(f'{label}: HTTP {e.code} in {time.time() - t0:.2f}s — {snippet!r}')
        return e.code, b''
    except Exception as e:  # noqa: BLE001 — diagnostics: report anything
        print(f'{label}: FAILED after {time.time() - t0:.2f}s — {e!r}')
        return None, b''


# 1. healthz — exempt from the limiter (searx/limiter.py filter_request),
#    so even a non-browser UA is fine here.
probe('GET /healthz        ', 'http://127.0.0.1:8080/healthz',
      headers={'User-Agent': 'python-healthcheck'})

# 2. HTML UI — only the User-Agent filter applies outside /search.
status, body = probe('GET / (HTML UI)   ', 'http://127.0.0.1:8080/')
if status == 200 and b'<title' not in body.lower():
    print('   WARNING: 200 but no <title> — unexpected body, check logs')

# 3. recoll-webui reachability over the `library` network (service DNS).
probe('GET recoll:8080     ', 'http://recoll:8080/',
      headers={'User-Agent': UA, 'Accept': ACCEPT})

# 4. JSON API end-to-end through the recoll engine.
qs = urllib.parse.urlencode({'q': query, 'format': 'json'})
status, body = probe(f'GET /search?q={query}&format=json', f'http://127.0.0.1:8080/search?{qs}')
if status == 302:
    print('   NOTE: 302 -> / means the Sec-Fetch-Mode filter fired: the probe did not')
    print('   send Sec-Fetch-Mode: navigate (or server.base_url changed). Browsers always send it.')
elif status == 429:
    print('   NOTE: 429 = a bot filter rejected the request. Causes, in filter order:')
    print('     - User-Agent looks like a bot (curl/wget/python-urllib/...)')
    print('     - Accept missing text/html, Accept-Encoding missing gzip/deflate,')
    print('       or Accept-Language missing')
    print('     - ip_limit budget exceeded: 15 req/20s burst, 150/600s long-term,')
    print('       and only 4 req/hour/IP for format=json (API_MAX). Repeated runs of')
    print('       this script from the same IP will hit the JSON budget — add the IP')
    print('       to botdetection.ip_lists.pass_ip in limiter.toml, or wait an hour.')
elif status == 200 and body:
    try:
        data = json.loads(body)
        results = data.get('results', [])
        print(f'   {len(results)} result(s)')
        recoll = [r for r in results if r.get('engine') == 'recoll library']
        for r in results[:3]:
            print(f"   - [{r.get('categories', '?')}] {r.get('title', '?')!r} -> {r.get('url', '?')}")
        if recoll:
            print(f'   recoll engine: {len(recoll)} result(s), e.g. {recoll[0].get("url")!r}')
        bad = [r for r in results if str(r.get('url', '')).startswith('file://')]
        if bad:
            print(f'   WARNING: {len(bad)} result(s) still file:// — mount_prefix does not')
            print('   match the paths recoll indexed (check the engine entry in settings.yml).')
        elif not results:
            print('   NOTE: 0 results — the query may simply match nothing in the index.')
            print('   If recoll has content, check: engine "enable_http: true" (plain-HTTP')
            print('   backends are otherwise blocked by the per-engine https-only network),')
            print('   and that the query runs without a categories= filter (anonymous')
            print('   queries default to the "general" category only).')
    except ValueError as e:
        print(f'   WARNING: 200 but body is not JSON ({e})')
EOF

echo
echo "== valkey (limiter backend) =="
V=$(docker ps --format '{{.Names}}' | grep -i valkey | head -n 1)
[ -n "$V" ] || V=offline-library-valkey
if docker container inspect "$V" >/dev/null 2>&1; then
  docker exec "$V" valkey-cli ping 2>&1 || echo "valkey not answering"
else
  echo "no valkey container (${V}) — server.limiter=true is a NO-OP without it"
  echo "(searx/limiter.py logs 'The limiter requires Valkey' and skips installing)"
fi