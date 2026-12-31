# Flourish OpenCode

Fork: https://github.com/inductivebias/opencode

Work proceeds in small stages:

1. Build and run a native Mac desktop `.app`, including its backend from this fork.
2. Enforce the Flourish gateway, approved models and telemetry policy.
3. Add Google sign-in, refresh and group authorization, then sign/notarize the Mac release.
4. Qualify authenticated remote access, then a mobile browser interface.

This first build is an upstream baseline, **not yet the restricted team client**.
No model inference or live Google SSO is tested by these build checks.

## Build on your Mac

Use macOS 13 or later, Xcode Command Line Tools (`xcode-select --install`), Rust
installed via rustup, and the Bun version in `package.json` (currently 1.4.4).
Intel Macs also need `nasm` (`brew install nasm`). The script installs the Rust
toolchain pinned in `packages/desktop/rust-toolchain.toml` (currently 1.99.1).

```sh
git clone https://github.com/inductivebias/opencode.git
cd opencode
git checkout lj-flourish-client
bash script/flourish/build-mac.sh
```

The script builds the backend and native Rust desktop, then packages
`dist/flourish/app/Flourish OpenCode Dev.app`. It uses the upstream `release-quick`
profile and embeds assets in Rust, avoiding the upstream Python asset-packaging
and code-layer scripts. Build dependencies require network access. Allow time
and disk space for the first Rust build; later builds reuse Cargo's cache.

The backend checks use temporary data directories and a loopback-only server:
version/help, authenticated API access, and rejection without credentials. The
desktop checks its bundle signature and metadata and renders the real app
offscreen to `dist/flourish/desktop.png` with a separate temporary profile.
They do not attach to your existing OpenCode server or send model requests.

To inspect the UI with persistent but separate development data:

```sh
RUNE_DIRS_ROOT="$PWD/dist/flourish/manual-profile" \
OPENCODE_DISABLE_AUTOUPDATE=1 OPENCODE_DISABLE_MODELS_FETCH=1 \
"dist/flourish/app/Flourish OpenCode Dev.app/Contents/MacOS/opencode-desktop" \
  --server http://127.0.0.1:9 --scene no-server
```

This intentionally shows the disconnected UI. Window behavior, keyboard input,
real server connection, streaming and sign-in still need interactive acceptance.
The `.app` contains the same-checkout backend in `Contents/Resources/opencode-cli`.
The backend currently omits embedded browser UI; mobile/web packaging comes later.

## Build using GitHub Actions

The **Flourish Mac desktop** workflow builds on native Apple Silicon and Intel
Mac runners. Download your architecture's artifact from a successful run: it
contains the zipped `.app`, `SHA256SUMS`, a source/build receipt and the rendered
desktop image. Intel's bundled backend uses the baseline target (no AVX2).

These are ad-hoc-signed development builds, not Developer ID signed or notarized
releases. Build locally for initial testing; normal team distribution needs our
Apple signing identity and notarization. Do not disable Gatekeeper globally.

## Later stages

Google group access, including approved agent identities, belongs to the Flourish
gateway. The client should not hold shared provider keys. Policy must cover
alternate providers, custom URLs/packages, catalogs, automatic updates, optional
engine downloads and telemetry exporters, and survive user/project overrides.
Shell tools run on the session host; its network policy is a separate boundary.

For remote access, first qualify authenticated connections to servers we control.
Then test the browser interface on a phone before deciding on a native mobile app.
The upstream third-party tunnel is not an approved Flourish transport by default.
