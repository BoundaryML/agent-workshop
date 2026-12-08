# Build a self-improving agent with BAML

A chatbot that writes, saves, and reuses its own tools. Everything runs in one BAML program:
the web server, the agent loop, the code sandbox, the tool store, and the chat history.

The step-by-step guide is in [`page/`](page/README.md).

## Setup

```sh
brew install baml                  # or follow boundaryml.com/quickstart
claude                             # log in to Claude Code once (or use an API key, see below)
baml cloud auth login              # Boundary Cloud: free, no credit card
baml agent install                 # the BAML skill, so your coding agent writes current BAML
```

The model is one constant in `baml_src/clients.baml`. It defaults to your local Claude Code
login; swap in `anthropic.Client` or `openai.ResponsesClient` if you have an API key.

Point `[boundary].project` in `baml.toml` at your own Boundary Cloud project:

```sh
baml cloud projects create agent-workshop --org <your-org>
baml cloud projects list --org <your-org>   # check the name: it may get a suffix, like agent-workshop-1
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
| `step-5-code-mode` | The model writes BAML; `create_baml_program` compiles it against our functions. A watchdog cancels code that runs longer than 30 seconds. |
| `step-6-observability` | Spans labeled with the chat, queried with `baml query`. |
| `step-7-dynamic-tools` | The agent saves tools to `agent_tools/`, lists them with reflection, and reuses them. A fake mail API (`/mail/send`) to play with. |
| `step-8-search` | Built-in `host.search(query)` and `host.describe(target)`: the agent looks up saved tools, built-ins, the server's own HTTP APIs (like the mail API), and `baml.*` docs. Saved tools are listed one line each in the prompt. |
| `step-9-dashboard` | A Boundary Cloud dashboard of our own (`dashboards/agent.html`): chats, turns, and a trace page that hides the plumbing. Preview it at `/dashboard`. |
| `step-10-persistence` | Chats saved to `.data/chats/`, reopened after a restart and replayed through the same UI events. |
| `step-11-self-repair` | A switch makes the mail API require a `User-Agent` header; the saved tool breaks and the agent repairs it. |
| `step-12-approvals` | Tools marked "Ask me before it runs" pause the loop. The step is saved with the chat; the next request approves or denies it. |
| `step-13-secrets` | API keys the model never sees: code asks for `host.secret("NAME")`, a missing key pauses the run for a password box, values are redacted from every result, and a rejected key can be replaced from the Secrets tab or by the agent with `host.request_secret("NAME")`. |
| `step-14-memory` | The agent keeps a `MEMORY.md` of how you like to be talked to, rewritten by an `update_memory` action and read on every step. |
| `step-15-users` | Each turn's trace context says who sent it (`distinct_id`) and carries tags (`chat`, `turn`, `message`). The dashboard adds a funnel, a users table and a page per user. |

## Try it

- What are the top 5 stories on Hacker News right now?
- Compare pikachu and charizard.
- Save a tool that gets the top Hacker News stories, then one that looks up a pokemon.
- Make yourself a tool that gets the current weather for any city (open-meteo, no key needed).
- Ask it to email someone, without saying how. It finds the mail API with `host.search` / `host.describe`.
- Ask "What does baml.fs let you do?" It answers from `host.describe("baml.fs")`.
- Save a tool named send_email(to, subject, body) that sends through the mail API, then email team@example.com today's top HN story.
- Turn on "Require a User-Agent header" in the sidebar (or `curl -X PUT localhost:4321/mail/settings -d '{"require_user_agent": true}'`), then ask it to send another email. The tool fails, and the agent fixes it.
- Tick "Ask me before it runs" on `send_email` in the Tools panel, and ask for an email again.
- Ask "can we add a tool to search the Exa API?" and paste your key into the card when it asks. The Secrets tab shows the name; the value stays in `.data/secrets.json`.
- Tell it "from now on, talk to me concisely", open a new chat, and ask anything. Check the Memory tab, or `MEMORY.md`.
- Add a tool that looks up a Rust crate on crates.io, then compare serde and tokio.
- Open `http://127.0.0.1:4321/?user=ana` and `?user=ben` in two tabs and chat as both. Then open `/dashboard` for the funnel and the users table.

## Observe it

```sh
baml query "SELECT span_name, status, duration / 1e6 AS ms FROM spans
  WHERE span_name IN ('user.NextStep', 'user.run_code', 'user.save_tool')
  ORDER BY start_time DESC LIMIT 20"
baml cloud dashboards create dashboards/agent.html --key agent --name "Agent activity"
```

Preview the dashboard before you upload it: with `baml run main` running, open
http://127.0.0.1:4321/dashboard. It answers the page's queries with `baml query`, so it shows
the same data as the cloud. After an edit, upload it again with
`baml cloud dashboards update <id> --file dashboards/agent.html` (`baml cloud dashboards list`
shows the id).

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
| `baml_src/tools/search.baml` | `search` and `describe`: one catalog of built-in tools, saved tools, and the server's HTTP APIs |
| `baml_src/agent/secrets.baml` | The secrets vault: `secret()`, which secrets a program needs, redaction |
| `baml_src/agent/memory.baml` | `MEMORY.md`: read on every step, rewritten by `update_memory` |
| `baml_src/chats.baml` | Saved conversations, including a step paused for approval |
| `baml_src/mail/mail.baml` | The fake mail API (`/mail/send`, `/mail/settings`); sent mail goes to `.data/outbox.jsonl` |
| `web/index.html` | The whole UI, one file |
| `dashboards/agent.html` | The Boundary Cloud dashboard |
| `baml_src/server/dashboard.baml` | `/dashboard`: preview the dashboard locally with live data |

## Styling pages and dashboards

The guide, the agent's chat UI, the examples and new dashboards all use one light,
editorial look. [`AGENTS.md`](AGENTS.md#ui-styling) describes it, with tokens to paste. Open
[`page/examples/dashboard.html`](page/examples/dashboard.html) to see a complete example.

### Dashboards for Boundary Cloud

[`dashboards/agent.html`](dashboards/agent.html) follows the same look. Boundary's
[dashboard template](https://github.com/BoundaryML/boundary-dashboard-template) has the full
rules; these are the ones that matter here. When you write or restyle one, by hand or with a
coding agent:

- **One file, no network.** A dashboard is a single HTML file (5 MiB at most), uploaded once
  per project and shared by every environment. It can't load anything: no web fonts, no CDN
  scripts. Fonts fall back through the stacks in `AGENTS.md`. No cookies, `localStorage` or
  forms either, and set text with `textContent`, never `innerHTML`.
- **Declare the tokens on `body`, not `:root`.** Boundary sets its own theme variables
  (`--bg`, `--fg`, `--muted`, `--line`, `--accent`, `--font`, ...) on `<html>` and switches
  them for dark mode. Paste the `AGENTS.md` block into a `body{...}` rule, so yours win and the
  page stays light. A `var(--x)` you didn't define renders as nothing.
- **Get data from `boundary.query(sql)`.** It resolves to `{ rows, columns, outcome }`, one
  object per row, keyed by column name. It doesn't exist when you open the file on its own, so
  preview it at `/dashboard` (see "Observe it").
- **Keep every view custom.** Don't send people to Boundary's own trace viewer or query page
  (`boundary.openSpan`, `boundary.openProcess`). This dashboard draws its own pages: the
  overview, one chat (`#/chat/<id>`), one user (`#/user/<id>`, from step 15) and one turn with
  a step's details (`#/turn/<id>/<span>`).
- **Route on `location.hash`.** Set it in a click handler and redraw on `hashchange`. Don't use
  `<a href="#...">`: inside Boundary's frame it navigates the frame away.
- **Hide the plumbing.** Every `spawn`, lambda included, is a `future` span, and a cancelled
  one (a timeout's timer, our `run_code` watchdog) shows as an error. Show people your own
  functions (`span_name LIKE 'user.%'`) and HTTP requests (`span_type = 'network_span'`), walk
  `parent_span_id` past everything else, and label each row by what it is: model, code, tool,
  `GET`.
- **Colour means something.** Grey bars and plain numbers by default. Green and red pills only
  for a status, one purple accent for the biggest or current thing.
- **Tables:** small uppercase headers, no vertical lines, numbers right-aligned with
  `font-variant-numeric: tabular-nums`, times and ids in Geist Mono.
- **Check the columns** with `baml cloud recordings schema` before you write a query, and try
  the query with `baml query --output-format json "<sql>"`.

## Known BAML issues this works around (toolchain 0.27.0)

- The `claude_code` client sends the output schema straight to the CLI's `--json-schema`,
  which only accepts an object. AI functions that return a string, list, or union fail with
  "the Claude Code CLI exited with code 1". Every AI function here returns a class.
- `await baml.future.all(xs.map((x) -> { spawn { ... } }))` loses its element type (E0155).
  Annotate the result: `let bodies: string[] = await baml.future.all(futures);`.
