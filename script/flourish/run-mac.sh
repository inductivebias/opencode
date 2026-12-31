#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
pilot_root="$PWD/dist/flourish/local-pilot"
app_root="$PWD/dist/flourish/app/Flourish OpenCode Dev.app/Contents"
desktop="$app_root/MacOS/opencode-desktop"
backend="$app_root/Resources/opencode-cli"
[ "$(uname -s)" = Darwin ] || { echo "Run this launcher on macOS." >&2; exit 2; }
[ -x "$desktop" ] && [ -x "$backend" ] || { echo "Build the app with bash script/flourish/build-mac.sh first." >&2; exit 2; }

umask 077
mkdir -p "$pilot_root"
run_dir="$(mktemp -d "$pilot_root/run.XXXXXX")"
server_pid=""
desktop_pid=""
cleanup() {
  for pid in "$desktop_pid" "$server_pid"; do
    if [ -n "$pid" ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
  done
  rm -f "$run_dir/auth.curl"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export RUNE_DIRS_ROOT="$pilot_root/desktop"
export XDG_DATA_HOME="$pilot_root/data" XDG_CONFIG_HOME="$pilot_root/config"
export XDG_CACHE_HOME="$pilot_root/cache" XDG_STATE_HOME="$pilot_root/state"
export OPENCODE_CONFIG_DIR="$pilot_root/config"
export OPENCODE_DISABLE_PROJECT_CONFIG=1 OPENCODE_DISABLE_MODELS_FETCH=1 OPENCODE_DISABLE_AUTOUPDATE=1
export OPENCODE_PASSWORD="$(openssl rand -hex 32)"
export OPENCODE_SERVER_PASSWORD="$OPENCODE_PASSWORD"
unset OPENCODE_SERVER_URL OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_HEADERS
printf 'user = "opencode:%s"\n' "$OPENCODE_PASSWORD" > "$run_dir/auth.curl"

"$backend" serve --hostname 127.0.0.1 --port 0 > "$run_dir/server.log" 2>&1 &
server_pid=$!
server_url=""
server_ready=false
for ((attempt = 0; attempt < 60; attempt++)); do
  if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
  server_url="$(sed -nE 's/^server listening on (http:\/\/127\.0\.0\.1:[0-9]+)$/\1/p' "$run_dir/server.log" | head -1)"
  if [ -n "$server_url" ] && curl --config "$run_dir/auth.curl" --silent --fail --max-time 2 "$server_url/api/info" > "$run_dir/info.json"; then
    server_ready=true
    break
  fi
  sleep 1
done
if [ "$server_ready" != true ]; then
  echo "The bundled backend did not start. See $run_dir/server.log" >&2
  exit 1
fi
denied="$(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' "$server_url/api/info")"
[ "$denied" = 401 ] || { echo "The local backend did not require authentication." >&2; exit 1; }

printf '%s\n' "$server_url" > "$run_dir/server.url"
echo "Local backend ready: $server_url (authentication checked)"
echo "Pilot data: $pilot_root"
echo "Run logs: $run_dir"
echo "Quit Flourish OpenCode Dev to stop this pilot backend."
"$desktop" --server "$server_url" > "$run_dir/desktop.log" 2>&1 &
desktop_pid=$!
wait "$desktop_pid"
desktop_pid=""
