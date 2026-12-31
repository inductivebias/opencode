export * as Flourish from "./flourish.js"

import { Config } from "@opencode/schema/config"
import { ConfigAgent } from "@opencode/schema/config/agent"

declare const OPENCODE_CHANNEL: string

// A distribution choice compiled into the bundled backend, not a user setting.
export const enabled = typeof OPENCODE_CHANNEL === "string" && OPENCODE_CHANNEL === "flourish"

// The gateway stays unavailable until its URL and sign-in contract are qualified.
export const connections = {
  litellm: "Flourish (awaiting setup)",
  openai: "My ChatGPT / Codex",
  "claude-agent": "My Claude",
} as const

export function provider(id: string) {
  return !enabled || id === "openai" || id === "claude-agent"
}

export function integration(id: string, source?: unknown) {
  return !enabled || source === "mcp" || Object.hasOwn(connections, id)
}

export function name(id: string, fallback: string) {
  if (!enabled) return fallback
  return connections[id as keyof typeof connections] ?? fallback
}

export function method(id: string, value: { readonly type: string; readonly id?: string }, source?: unknown) {
  if (!enabled || source === "mcp") return true
  return (
    (id === "openai" && value.type === "oauth" && value.id === "chatgpt-token-sharing") ||
    (id === "claude-agent" && value.type === "external" && value.id === "claude-login")
  )
}

export function credential(id: string, value: { readonly type: string; readonly methodID?: string }, source?: unknown) {
  return method(id, { type: value.type, id: value.methodID }, source)
}

// Local/project/remote config may customize tools and prompts, but not the billing route.
export function config(info: Config.Info) {
  if (!enabled) return info
  return new Config.Info({
    ...info,
    providers: undefined,
    identities: undefined,
    plugins: undefined,
    update: "disable",
    agents:
      info.agents &&
      Object.fromEntries(
        Object.entries(info.agents).map(([id, agent]) => [id, new ConfigAgent.Info({ ...agent, request: undefined })]),
      ),
  })
}

export function request(id: string, url: string) {
  if (!enabled) return
  const target = new URL(url)
  if (
    id === "openai" &&
    target.origin === "https://api.openai.com" &&
    target.pathname.startsWith("/v1/") &&
    !target.username &&
    !target.password
  )
    return
  throw new Error("This model endpoint is not enabled in Flourish OpenCode. Select an approved connection.")
}

export function claudeEnvironment(env: Record<string, string | undefined>) {
  if (!enabled) return env
  const clean = { ...env }
  for (const key of Object.keys(clean)) {
    if (
      key.startsWith("ANTHROPIC_") ||
      key.startsWith("CLAUDE_CODE_USE_") ||
      key === "CLAUDE_CODE_OAUTH_TOKEN" ||
      key === "CLAUDE_CODE_API_KEY_HELPER_TTL_MS" ||
      key === "CLAUDE_CODE_EXTRA_BODY" ||
      key === "CLAUDE_CODE_CUSTOM_HEADERS"
    )
      clean[key] = undefined
  }
  return clean
}
