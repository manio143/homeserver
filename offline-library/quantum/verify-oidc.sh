#!/usr/bin/env bash
# Verify FileBrowser Quantum's OIDC redirect_uri is the https callback
# Authentik must have registered (D24). Run on the server:
#   ./offline-library/quantum/verify-oidc.sh https://files.<domain>
# Follows no redirects; inspects the 302 from /api/auth/oidc/login and
# probes /api/auth/oidc/callback with a bogus state (expect 400, which
# proves the OIDC provider initialized — 500 here means it did not).
# Also prints the exact error Quantum last logged for the callback.
set -uo pipefail

base="${1:-}"
if [ -z "$base" ]; then
  echo "usage: $0 https://files.<domain>" >&2
  exit 2
fi
base="${base%/}"

fail=0

echo "== 1. redirect_uri sent to Authentik =="
headers="$(curl -sS --max-time 20 -D - -o /dev/null "$base/api/auth/oidc/login" 2>&1)" \
  || { echo "FAIL: cannot reach $base/api/auth/oidc/login"; exit 1; }
location="$(printf '%s\n' "$headers" | grep -i '^location:' | head -1 | sed 's/^[^:]*: //' | tr -d '\r')"
echo "Location: ${location:-<none>}"

redirect_uri="$(printf '%s' "$location" | python3 -c '
import sys, urllib.parse
q = urllib.parse.parse_qs(urllib.parse.urlparse(sys.stdin.read().strip()).query)
print(q.get("redirect_uri", [""])[0])
' 2>/dev/null || true)"
echo "redirect_uri: ${redirect_uri:-<missing>}"

case "$redirect_uri" in
  https://*api/auth/oidc/callback) echo "PASS: https callback" ;;
  http://*) echo "FAIL: redirect_uri is http — proxy is not sending X-Forwarded-Proto/Host (or trustProxyHeaders is off)"; fail=1 ;;
  "") echo "FAIL: no redirect_uri in Location header"; fail=1 ;;
  *) echo "FAIL: unexpected redirect_uri"; fail=1 ;;
esac

echo
echo "== 2. callback route reachable (bogus state -> expect 400) =="
cb="$(curl -sS --max-time 20 -w '\nHTTP %{http_code}\n' "$base/api/auth/oidc/callback?code=bogus&state=bogus" 2>&1)"
echo "$cb"
case "$cb" in
  *'HTTP 400'*) echo "PASS: provider initialized (400 = bad state, not a 500)" ;;
  *'HTTP 500'*) echo "FAIL: 500 on callback — see JSON message above / logs below"; fail=1 ;;
  *) echo "WARN: unexpected status"; fail=1 ;;
esac

echo
echo "== 3. last OIDC errors in container logs =="
if command -v docker >/dev/null 2>&1 && docker inspect offline-library-quantum >/dev/null 2>&1; then
  docker logs offline-library-quantum --tail 200 2>&1 \
    | grep -iE 'failed to exchange token|failed to fetch user info|no valid username|OIDC provider|invalid OIDC state|failed to verify' \
    | tail -10 || echo "(no matching error lines in last 200 log lines)"
else
  echo "(container offline-library-quantum not found — check Coolify logs instead)"
fi

exit "$fail"
