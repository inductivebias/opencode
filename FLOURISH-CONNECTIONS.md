# Flourish model connections

Local implementation, 2026-12-31. The connection restrictions are implemented in the OpenCode client distribution and its bundled local backend. The gateway remains disabled while its service URL and sign-in contract are pending. This work does not change the shared gateway or deploy infrastructure.

Use one model picker. Make Flourish the default group, backed by our existing LiteLLM service. Add personal account entries only for the supported connections below. Show the model name and who pays, such as `Claude Sonnet · Flourish` or `Claude Sonnet · My account`. Hide other providers, custom endpoints, API-key forms, and provider marketplaces from the Flourish connection flow. Keep normal project and editor settings.

| Connection | User experience | Implementation |
| --- | --- | --- |
| Flourish | Sign in with Google once, then restore and refresh that sign-in. Show only models the gateway permits for that person. | Reuse the gateway provider and the existing Flourish authentication contract. |
| My ChatGPT / Codex | Restore a saved account, or show one sign-in action. No direct OpenAI API-key option. | Reuse OpenCode's ChatGPT connector. This uses the subscription inside OpenCode; it does not turn OpenCode into the Codex CLI. |
| My Claude | Detect the installed Claude Code login, or explain the one local sign-in step. | Reuse the built-in Claude Agent connection and constrain it to the approved account mode. |
| My Antigravity | Offer it once its local connection is qualified. | Use the official runtime through its supported interface. Keep this entry out of the first rollout until that adapter works. |

OpenCode documents ChatGPT subscription sign-in and authenticated LiteLLM model discovery. Its LiteLLM browser-login flow needs proxy version 1.99.0 or later. The old Flourish handoff recorded 1.116.0, which meets that version requirement, but the deployed revision and authentication configuration still need verification. [Provider documentation](https://opencode.ai/docs/providers/)

Claude Agent already runs the installed Claude Code binary. It also supports API keys and alternate endpoints, so enabling its provider ID alone does not enforce the personal-subscription choice. [Claude Agent documentation](https://opencode.ai/docs/claude-agent/)

Google permits a UI around its unmodified Antigravity runtime, including ACP. It does not permit transferring Antigravity tokens into an unrelated model loop or using the runtime as a raw inference proxy. Antigravity is therefore an agent connection, not another Gemini model endpoint. Google AI Ultra's separate third-party sign-in is not automatically equivalent to an Antigravity account. [Antigravity FAQ](https://antigravity.google/docs/faq/), [ACP interface](https://antigravity.google/docs/ide/extensions/acp/)

## Client implementation

1. `packages/core/src/flourish.ts` owns the connection IDs, names, credential methods and endpoint rules. The `flourish` backend build channel enables this profile at compile time. A runtime environment variable cannot turn it off. The separately installed upstream app keeps its own behavior and configuration.
2. The backend exposes three connection rows: `Flourish (awaiting setup)`, `My ChatGPT / Codex`, and `My Claude`. Flourish has no sign-in method or models until its contract is qualified. ChatGPT offers only `chatgpt-token-sharing`; Claude offers only the built-in `claude-login` connection. Existing legacy Codex OAuth credentials require a new sign-in through the supported method. MCP tool authentication remains separate.
3. Config loading removes provider, identity and plugin overrides, plus agent request headers/body overrides, from every configuration layer. Prompts, tools and normal project settings remain available. External plugins are blocked in this first distribution because they can alter model requests. Built-in connectors remain available. Provider and credential checks apply before asynchronous plugin activation completes, so a cold CLI start does not briefly expose the unrestricted catalog. Existing upstream managed policies still apply, but the distribution allowlist does not depend on their loading order.
4. Available models require an approved connection. Saved or environment API keys cannot activate these providers. Direct credential imports and unsupported connection methods are rejected by the local API. OpenAI model requests must target `https://api.openai.com/v1/`. Claude runs through the installed official runtime with API-key, alternate-provider and endpoint environment overrides removed; its account probe must report a first-party Claude subscription login. Provider packages and custom aliases cannot be changed through configuration.
5. The native picker groups Flourish first and personal accounts below it. Provider labels identify the selected account route. A missing configured or previously selected model does not select another provider automatically. The agent loop, session format and streaming implementation are unchanged; the HTTP endpoint check runs before the existing transport.

Flourish sign-in should use a per-person credential that our existing gateway accepts. OpenCode already has OIDC identities with refresh, but an IAP browser cookie is not proof that its native flow will work. Verify issuer, client registration, token type, audience and refresh against the existing Flourish auth contract first. Reuse that flow through a small connector if it is not a direct match. No shared provider or LiteLLM master key belongs in the app. This proposal does not depend on buying LiteLLM's packaged SSO or JWT feature. [OpenCode company sign-in](https://opencode.ai/docs/enterprise/#company-sign-in)

For personal accounts, restore credentials through the existing connector or official local runtime. Do not create our own token-file import system. A first sign-in or renewed consent may still require the user's browser. Personal usage does not pass through LiteLLM, so its spend ledger cannot account for those requests. Keep the billing label explicit. Any central session recording for personal routes would be a separate feature and decision.

## Rollout and checks

The compiled CLI passed isolated local API checks. The old binary exposed 341 integrations in the final baseline run; the new binary exposed exactly the three approved rows. Dummy API keys saved through the old binary stayed inactive after restarting the new binary. Environment keys, project and inline provider overrides, and an external plugin did not activate a model route. Eight direct API attempts to add unsupported credentials, endpoints or methods returned HTTP 400. Unapproved detail routes returned 404 and unauthenticated local requests returned 401. Separate checks covered the OpenAI endpoint rule, Claude account and environment restrictions, and unchanged behavior in the upstream `dev` build channel. These checks used temporary profiles and no paid model calls.

The Apple Silicon Mac app built successfully and passed bundle signature, metadata and version checks. The local pilot was restarted with its existing profile. Its bundled backend returned the three approved connection rows, and local socket inspection confirmed that the native app connected to it. No screen access or image capture was used. Interactive sign-in and chat remain for the user's manual test.

PR verification also passed the repository lint and type checks (34 package tasks), the core and server CI TypeScript compilers, all 14 desktop guardrails, and 133 existing regression tests with one skip. The review caught and fixed Claude plan-name handling: the runtime can return `Claude Team` and omit `tokenSource` for a valid saved login. A targeted check reproduced that rejection before the fix, then accepted the supported subscription names while rejecting API-key, external-cloud and logged-out accounts.

Run `bash script/flourish/run-mac.sh` to test the built app. In the connection picker, confirm the three rows and the disabled Flourish entry. Connect My ChatGPT / Codex, choose a model, send a short message, cancel a response, and resume that conversation. If Claude Code is installed, run `claude auth login` with a Claude subscription account, then connect My Claude and repeat the chat test. Test sign-out and failure on each route without switching accounts automatically. UI testing stays manual; screen access through ChatGPT is not needed.

Once the service URL arrives, inspect its authentication contract, wire the approved gateway connection, and test Google sign-in and model discovery end to end. The following acceptance checks remain for that rollout and for live personal accounts:

- Mac and CLI expose only approved connections and models, including after restart.
- User config, project config, environment API keys, saved credentials, and direct API calls cannot add an unapproved route or redirect an allowed one.
- Google sign-in, refresh, sign-out, expired access and gateway outage behave without falling back to a personal account.
- Personal sign-in and quota failures stay on the selected personal connection.
- A gateway model-list change reaches the picker without rebuilding the app.
- Streaming, cancellation, tool calls and session resume work on each enabled route.

These controls cover the shipped client's model path. They are not an operating-system network sandbox for arbitrary shell commands or replacement binaries.

Main implementation files: `packages/core/src/flourish.ts`, `config.ts`, `integration.ts`, `provider.ts`, `model.ts`, `session/model-request.ts`, the Claude Agent probe and query options, the local server's integration and credential handlers, and `packages/desktop/features/connect/src/view.rs`. Live Google SSO, personal account refresh, model inference, cancellation, tool calls and resume still need acceptance testing. The gateway model list and Antigravity adapter are pending.
