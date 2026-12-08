# Build a self-improving agent with BAML

A chatbot that writes, saves, and reuses its own tools. Everything runs in one BAML program:
the web server, the agent loop, the code sandbox, the tool store, and the chat history.

The step-by-step guide is in [`page/`](page/README.md).

## Setup

```sh
brew install baml                  # or follow boundaryml.com/quickstart
claude                             # log in to Claude Code once (or use an API key, see below)
baml cloud auth login              # Boundary Cloud: free, no credit card
```

The model is one constant in `baml_src/clients.baml`. It defaults to your local Claude Code
login; swap in `anthropic.Client` or `openai.ResponsesClient` if you have an API key.

Point `[boundary].project` in `baml.toml` at your own Boundary Cloud project:

```sh
baml cloud projects create agent-workshop --org <your-org>
```

## Run

```sh
baml run main                      # http://127.0.0.1:4321 (set ADDR to change it)
baml test                          # offline tests: no model or network calls
```

## Workshop steps

Each step is a git tag. `git checkout step-5-code-mode` to catch up.

| Tag | What it adds |
|---|---|
| `step-1-ui` | Chat UI served by `baml.http.Server`, streaming server-sent events. The bot echoes. |
| `step-2-ai-functions` | Clients, AI functions, structured output (`demos/ai_functions.baml`). |
| `step-3-tools` | One built-in tool, `http_request`. `tools: [...]` turns an AI function into an agent. |
| `step-4-agent-loop` | Our own while loop. The model picks an action from a union type. |
| `step-5-code-mode` | The model writes BAML; `create_baml_program` compiles it against our functions. |
| `step-6-observability` | Spans, `baml query`, and a Boundary Cloud dashboard (`dashboards/agent.html`). |
| `step-7-dynamic-tools` | The agent saves tools to `agent_tools/`, lists them with reflection, and reuses them. |
| `step-8-persistence` | Chats saved to `.data/chats/`, reopened after a restart. |
| `step-9-self-repair` | A fake mail API with a switch that breaks saved tools; the agent repairs them. |
| `step-10-approvals` | Tools marked "Ask me before it runs" pause the loop. The step is saved with the chat; the next request approves or denies it. |
| `step-11-memory` | The agent keeps a `MEMORY.md` of how you like to be talked to, rewritten by an `update_memory` action and read on every step. |
| `step-12-secrets` | API keys the model never sees: code asks for `host.secret("NAME")`, a missing key pauses the run for a password box, values are redacted from every result, and a rejected key can be replaced from the Secrets tab or by the agent with `host.request_secret("NAME")`. |

## Try it

- What are the top 5 stories on Hacker News right now?
- Compare pikachu and charizard.
- Save a tool that gets the top Hacker News stories, then one that looks up a pokemon.
- Make yourself a tool that gets the current weather for any city (open-meteo, no key needed).
- Save a tool named send_email(to, subject, body) that POSTs JSON to http://127.0.0.1:4321/mail/send, then email team@example.com today's top HN story.
- Turn on "Require a User-Agent header" in the sidebar (or `curl -X PUT localhost:4321/mail/settings -d '{"require_user_agent": true}'`), then ask it to send another email. The tool fails, and the agent fixes it.
- Tick "Ask me before it runs" on `send_email` in the Tools panel, and ask for an email again.
- Tell it "from now on, talk to me concisely", open a new chat, and ask anything. Check the Memory tab, or `MEMORY.md`.
- Ask "can we add a tool to search the Exa API?" and paste your key into the card when it asks. The Secrets tab shows the name; the value stays in `.data/secrets.json`.
- Add a tool that searches the web with Exa (set `EXA_API_KEY` before `baml run main`).
- Add a tool that looks up a Rust crate on crates.io, then compare serde and tokio.

## Observe it

```sh
baml query "SELECT span_name, status, duration / 1e6 AS ms FROM spans
  WHERE span_name IN ('user.NextStep', 'user.run_code', 'user.save_tool')
  ORDER BY start_time DESC LIMIT 20"
baml cloud dashboards create dashboards/agent.html --key agent --name "Agent activity"
```

## Layout

| Path | What it holds |
|---|---|
| `baml_src/server/server.baml` | HTTP routes: the page, `/api/chat` (SSE), tools, chats |
| `baml_src/agent/agent.baml` | The agent loop and the conversation types |
| `baml_src/agent/agent_prompt.baml` | `NextStep`, the AI function that picks each action |
| `baml_src/agent/sandbox.baml` | Compiles and runs the model's code |
| `baml_src/agent/toolbox.baml` | The agent's saved tools: load, validate, save, delete |
| `baml_src/tools/` | The `http_request` tool and the reflection-based tool catalog |
| `baml_src/agent/approvals.baml` | Which tools need approval; pausing and resuming a step |
| `baml_src/agent/program.baml` | `create_baml_program`, the one place code is compiled at runtime |
| `baml_src/agent/secrets.baml` | The secrets vault: `secret()`, which secrets a program needs, redaction |
| `baml_src/agent/memory.baml` | `MEMORY.md`: read on every step, rewritten by `update_memory` |
| `baml_src/chats.baml` | Saved conversations, including a step paused for approval |
| `baml_src/mail/mail.baml` | The fake mail API (`/mail/send`, `/mail/settings`); sent mail goes to `.data/outbox.jsonl` |
| `web/index.html` | The whole UI, one file |
| `dashboards/agent.html` | The Boundary Cloud dashboard |

## Styling pages and dashboards

The guide, the agent's chat UI, the examples and new dashboards all use one light,
editorial look. [`AGENTS.md`](AGENTS.md#ui-styling) describes it, with tokens to paste. Open
[`page/examples/dashboard.html`](page/examples/dashboard.html) to see a complete example.

## Known BAML issues this works around (toolchain 0.27.0)

- The `claude_code` client sends the output schema straight to the CLI's `--json-schema`,
  which only accepts an object. AI functions that return a string, list, or union fail with
  "the Claude Code CLI exited with code 1". Every AI function here returns a class.
- `await baml.future.all(xs.map((x) -> { spawn { ... } }))` loses its element type (E0155).
  Annotate the result: `let bodies: string[] = await baml.future.all(futures);`.
