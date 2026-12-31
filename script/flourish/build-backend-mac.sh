#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
build_root="$PWD"
if [ "$(uname -s)" != Darwin ]; then
  echo "Run this script on macOS, or use the Flourish Mac build workflow." >&2
  exit 2
fi
command -v bun >/dev/null || { echo "Install the Bun version in package.json first." >&2; exit 2; }
xcode-select -p >/dev/null
build_bun="$(bun -e 'process.stdout.write(require("./package.json").packageManager.split("@")[1])')"
if [ "$(bun --version)" != "$build_bun" ]; then
  echo "This build requires Bun $build_bun." >&2
  exit 2
fi
case "$(uname -m)" in
  arm64) build_target=darwin-arm64 ;;
  x86_64) build_target=darwin-x64-baseline ;;
  *) echo "Unsupported Mac architecture." >&2; exit 2 ;;
esac

export HUSKY=0
bun install --frozen-lockfile
build_revision="$(git rev-parse HEAD)"
export OPENCODE_CHANNEL=flourish
export OPENCODE_VERSION="0.0.0-flourish.g${build_revision:0:12}"
export OPENCODE_TARGET="$build_target"
bun run packages/cli/script/build.ts --skip-install --skip-web-ui --outdir="$build_root/dist/flourish/cli"
build_binary="$build_root/dist/flourish/cli/cli-$build_target/bin/opencode"

# Exercise the compiled executable with separate data and no model requests.
smoke_directory="$(mktemp -d "${TMPDIR:-/tmp}/flourish-mac.XXXXXX")"
smoke_pid=""
cleanup() {
  if [ -n "$smoke_pid" ]; then
    kill "$smoke_pid" 2>/dev/null || true
    wait "$smoke_pid" 2>/dev/null || true
  fi
  rm -rf -- "$smoke_directory"
}
trap cleanup EXIT
export XDG_DATA_HOME="$smoke_directory/data"
export XDG_CONFIG_HOME="$smoke_directory/config"
export XDG_CACHE_HOME="$smoke_directory/cache"
export XDG_STATE_HOME="$smoke_directory/state"
export OPENCODE_CONFIG_DIR="$smoke_directory/config"
export OPENCODE_DISABLE_PROJECT_CONFIG=1
export OPENCODE_DISABLE_MODELS_FETCH=1
export OPENCODE_DISABLE_AUTOUPDATE=1
export OPENCODE_PASSWORD=flourish-local-build-smoke
unset OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_HEADERS
"$build_binary" --version
"$build_binary" --help > "$smoke_directory/help.txt"
"$build_binary" debug paths > "$smoke_directory/paths.txt"
"$build_binary" serve --hostname 127.0.0.1 --port 0 > "$smoke_directory/server.log" 2>&1 &
smoke_pid=$!
smoke_ready=false
for ((attempt = 0; attempt < 60; attempt++)); do
  if ! kill -0 "$smoke_pid" 2>/dev/null; then break; fi
  smoke_url="$(sed -nE 's/^server listening on (http:\/\/127\.0\.0\.1:[0-9]+)$/\1/p' "$smoke_directory/server.log" | head -1)"
  if [ -n "$smoke_url" ] && curl --silent --fail --max-time 2 --user "opencode:$OPENCODE_PASSWORD" "$smoke_url/api/info" > "$smoke_directory/info.json"; then
    smoke_ready=true
    break
  fi
  sleep 1
done
if [ "$smoke_ready" != true ]; then
  cat "$smoke_directory/server.log" >&2
  echo "Compiled Mac server failed its startup check." >&2
  exit 1
fi
smoke_denied="$(curl --silent --max-time 5 --output /dev/null --write-out '%{http_code}' "$smoke_url/api/info")"
if [ "$smoke_denied" != 401 ]; then
  echo "Unauthenticated local API request returned $smoke_denied; expected 401." >&2
  exit 1
fi

build_archive="flourish-opencode-$build_target.tar.gz"
tar -czf "$build_root/dist/flourish/$build_archive" -C "$build_root/dist/flourish/cli/cli-$build_target" .
(
  cd "$build_root/dist/flourish"
  shasum -a 256 "$build_archive" > SHA256SUMS
)
BUILD_REVISION="$build_revision" BUILD_TARGET="$build_target" bun -e '
await Bun.write("dist/flourish/build.json", JSON.stringify({
  revision: process.env.BUILD_REVISION,
  target: process.env.BUILD_TARGET,
  bun: Bun.version,
  version: process.env.OPENCODE_VERSION,
  checks: ["version", "help", "isolated paths", "authenticated local API", "unauthenticated API denied"],
  scope: "Unrestricted upstream baseline; provider and telemetry controls are a separate step."
}, null, 2) + "\n")
'
echo "Mac build and startup checks passed: dist/flourish/$build_archive"
