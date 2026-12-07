# Command Center tools with their own UI

Read before adding a Command Center tool that renders an interactive component in the chat. (A domain, its
seed and the page assistant are in core's `.cursor/rules/command-center-pattern.mdc`.) Everything
lives under `src/app/(secure)/(cc)/command-center/[domainSlug]/[[...id]]/`:

- `cc-chat-registry.ts`: `createToolUIRegistry({ <toolName>: Component })` (the key must equal the tool
  name), plus `createSuggestionsRegistry` and `createGreetingRegistry`, all from
  `@wayvo-ai/core/ui/command-center/registry`.
- `server/tools/*.ts`: one `WayvoTool` each (`description`, `inputSchema` (zod), `execute(args, { session,
  client })`; `stopForUI: true` renders the component and waits for the user), listed in `server/tools.ts`.
- `server/prompt.ts`: describe every tool for the model, or it is never called.
- `components/*.tsx`: the tool UIs.

A tool component receives `state` (persisted in `wv_chat_tool_state`, survives a reload), `setState(key,
value)`, `loaded`, `startLoadingState()`, `isReadonly` (a historical message: no interaction), `toolCallId`
and `setPendingToolCallId(id)` (blocks chat input until cleared).

Avoid flicker on reload: call `startLoadingState()` on mount while `!loaded`, and render a spinner until
both `loaded` and any query the settled view needs have finished, before showing a pending or approved
state.

Call actions with `useMutation` / `useQueryWithOptions` from `@wayvo-ai/core/client`, and
`invalidateQuery('<action>')` after the SSE event that changes the data.
