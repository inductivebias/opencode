#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."
build_root="$PWD"
[ "$(uname -s)" = Darwin ] || { echo "Run on macOS or use the Flourish Mac build workflow." >&2; exit 2; }
command -v rustup >/dev/null || { echo "Install Rust using rustup first." >&2; exit 2; }
case "$(uname -m)" in
  arm64) build_target=darwin-arm64; desktop_target=aarch64-apple-darwin ;;
  x86_64) build_target=darwin-x64-baseline; desktop_target=x86_64-apple-darwin
    command -v nasm >/dev/null || { echo "Install nasm (brew install nasm) first." >&2; exit 2; } ;;
  *) echo "Unsupported Mac architecture." >&2; exit 2 ;;
esac

# Compile and qualify the backend from this same checkout, without downloading a published CLI.
bash script/flourish/build-backend-mac.sh
build_revision="$(git rev-parse HEAD)"
export OPENCODE_RUNE_VERSION="0.0.0-flourish.g${build_revision:0:12}"
# Native engine sources accept a fixed set of channels; branding is set separately.
export OPENCODE_RUNE_BUILD_CHANNEL=local
export OPENCODE_RUNE_APP_NAME="Flourish OpenCode Dev"
export OPENCODE_RUNE_BUNDLE_ID=ai.flourishlabs.opencode.dev
export OPENCODE_RUNE_URL_SCHEME=flourish-opencode-dev
export OPENCODE_RUNE_TARGET="$desktop_target"
export OPENCODE_RUNE_PROFILE=release-quick
export OPENCODE_RUNE_BUNDLE_CLI=0
# Embed assets in Rust; upstream's external asset/layer packaging uses Python.
export OPENCODE_RUNE_BUNDLE_ASSETS=0 OPENCODE_RUNE_BUNDLE_I18N=0 OPENCODE_RUNE_LAYERS=0
export OPENCODE_RUNE_PGO_USE=0 OPENCODE_RUNE_LINK_ORDER=0 OPENCODE_RUNE_KEEP_SYMBOLS=1
export RUSTC_WRAPPER=""
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-3}"
(
  cd packages/desktop
  rustup toolchain install
  bash apps/desktop/scripts/build-app.sh "$build_root/dist/flourish/app"
)
build_app="$build_root/dist/flourish/app/$OPENCODE_RUNE_APP_NAME.app"
build_executable="$build_app/Contents/MacOS/opencode-desktop"
cp "$build_root/dist/flourish/cli/cli-$build_target/bin/opencode" "$build_app/Contents/Resources/opencode-cli"
printf '%s\n' "$OPENCODE_RUNE_VERSION" > "$build_app/Contents/Resources/opencode-cli.version"
codesign --force --sign - "$build_app/Contents/Resources/opencode-cli"
codesign --force --sign - "$build_app"
codesign --verify --deep --strict "$build_app"
plutil -lint "$build_app/Contents/Info.plist"
[ "$("$build_executable" --version)" = "opencode-rune $OPENCODE_RUNE_VERSION ($OPENCODE_RUNE_BUILD_CHANNEL)" ]
[ "$("$build_app/Contents/Resources/opencode-cli" --version)" = "opencode v$OPENCODE_RUNE_VERSION" ]

# Optional synthetic render. Normal builds do not capture any images.
if [ "${FLOURISH_RENDER_CHECK:-0}" = 1 ]; then
smoke_directory="$(mktemp -d "${TMPDIR:-/tmp}/flourish-desktop.XXXXXX")"
smoke_pid=""
cleanup() {
  if [ -n "$smoke_pid" ]; then
    kill "$smoke_pid" 2>/dev/null || true
    wait "$smoke_pid" 2>/dev/null || true
  fi
  rm -rf -- "$smoke_directory"
}
trap cleanup EXIT
export RUNE_DIRS_ROOT="$smoke_directory"
export OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_DISABLE_MODELS_FETCH=1
unset OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_HEADERS
rm -f "$build_root/dist/flourish/desktop.png"
"$build_executable" --server http://127.0.0.1:9 --scene no-server \
  --snap "$build_root/dist/flourish/desktop.png" > "$build_root/dist/flourish/desktop.log" 2>&1 &
smoke_pid=$!
for ((attempt = 0; attempt < 120; attempt++)); do
  if ! kill -0 "$smoke_pid" 2>/dev/null; then break; fi
  sleep 1
done
if kill -0 "$smoke_pid" 2>/dev/null; then
  echo "Desktop rendering exceeded 120 seconds." >&2
  cat "$build_root/dist/flourish/desktop.log" >&2
  exit 1
fi
if ! wait "$smoke_pid"; then
  smoke_pid=""
  cat "$build_root/dist/flourish/desktop.log" >&2
  exit 1
fi
smoke_pid=""
test -s "$build_root/dist/flourish/desktop.png"
fi
build_archive="flourish-opencode-desktop-$build_target.zip"
/usr/bin/ditto -c -k --norsrc --keepParent "$build_app" "$build_root/dist/flourish/$build_archive"
(
  cd "$build_root/dist/flourish"
  shasum -a 256 "$build_archive" > SHA256SUMS
)
BUILD_TARGET="$desktop_target" bun -e '
const path = "dist/flourish/build.json"
const receipt = await Bun.file(path).json()
receipt.desktop = { target: process.env.BUILD_TARGET, profile: "release-quick", signing: "ad-hoc; not notarized",
  checks: ["bundle signature", "Info.plist", "desktop and bundled backend version",
    ...(process.env.FLOURISH_RENDER_CHECK === "1" ? ["native offscreen rendering"] : [])] }
await Bun.write(path, JSON.stringify(receipt, null, 2) + "\n")
'
echo "Native Mac development app: dist/flourish/$build_archive"
