# Flourish OpenCode

Fork: https://github.com/inductivebias/opencode

The local build restricts model connections to Flourish, My ChatGPT / Codex, and My Claude. Flourish stays unavailable until its service URL and authentication contract are configured. Antigravity and other provider choices are hidden. The connection rules and pending live tests are in [Flourish model connections](FLOURISH-CONNECTIONS.md). Build checks do not test model inference or Google SSO.

## Build on your Mac

Use macOS 13 or later, Xcode Command Line Tools (`xcode-select --install`), Rust installed via rustup, and the Bun version in `package.json` (currently 1.4.4). Intel Macs also need `nasm` (`brew install nasm`). The script installs the Rust toolchain pinned in `packages/desktop/rust-toolchain.toml` (currently 1.99.1).

```sh
git clone https://github.com/inductivebias/opencode.git
cd opencode
git checkout dev
bash script/flourish/build-mac.sh
```

The script builds the backend and native Rust desktop, then packages `dist/flourish/app/Flourish OpenCode Dev.app`. It uses the upstream `release-quick` profile and embeds assets in Rust, avoiding the upstream Python asset-packaging and code-layer scripts. Build dependencies require network access. Allow time and disk space for the first Rust build; later builds reuse Cargo's cache. Set `CARGO_BUILD_JOBS=8` on a Mac with enough memory to compile eight jobs at once; the default is three.

The native desktop uses the supported `local` build channel and the Flourish bundle ID. The bundled CLI uses the `flourish` channel, which compiles in the connection restrictions. The native engine accepts a fixed set of channel names, so it cannot use `flourish` as its own channel.

The backend checks use temporary data directories and a loopback server: version/help, authenticated API access, and rejection without credentials. The desktop checks its bundle signature, metadata and version. Normal builds do not capture images. Developers can opt into a synthetic offscreen render with `FLOURISH_RENDER_CHECK=1`; it uses a separate temporary profile. These checks do not attach to an existing OpenCode server or send model requests.

## Test the local app

```sh
bash script/flourish/run-mac.sh
```

The launcher starts a password-protected backend on an available loopback port and connects the desktop to it. Data stays under `dist/flourish/local-pilot`. It checks authenticated API access and rejects unauthenticated access before opening the app. Quitting the app stops this backend. Provider sign-in is separate; the launcher does not copy credentials from your existing OpenCode profile. UI testing is manual; screen access through ChatGPT is not required.

Open the connection picker and confirm `Flourish (awaiting setup)`, `My ChatGPT / Codex`, and `My Claude`. Connect a personal account to test chat while the gateway is pending. My Claude uses the installed Claude Code login and requires a supported Claude subscription account. See the connection document for the manual acceptance steps. The `.app` contains the backend built from this checkout in `Contents/Resources/opencode-cli`. The backend omits embedded browser UI; mobile/web packaging comes later.

## Build using GitHub Actions

The **Flourish Mac desktop** workflow builds on native Apple Silicon and Intel Mac runners. Download your architecture's artifact from a successful run: it contains the zipped `.app`, `SHA256SUMS`, and a source/build receipt. Intel's bundled backend uses the baseline target (no AVX2).

These development builds use ad-hoc signing. Team distribution still needs our Apple signing identity and notarization. Build locally for initial testing without disabling Gatekeeper globally.

## Later stages

Google group access and per-person accounting belong to the Flourish gateway. The client should not hold shared provider keys. Gateway sign-in, remote access, optional engine downloads and telemetry policy still need qualification. Shell tools run on the session host; its network policy is a separate boundary.

For remote access, first qualify authenticated connections to servers we control. Then test the browser interface on a phone before deciding on a native mobile app. The upstream third-party tunnel is not an approved Flourish transport by default.
