# Agent notes

## Use the BAML skill

Always use the BAML skill (`baml-core`) when you read, write or run BAML in this repo. It
matches the installed toolchain, so trust it over what you remember about BAML.

If it isn't installed, install it first, from the repo root:

```sh
baml agent install
```

That writes `.claude/skills/baml-core/` (Claude Code) and `.agents/skills/baml-core/`
(Codex, OpenCode). Check for either folder before you start. They're gitignored, because
each toolchain version bundles its own copy: run `baml agent install` again after upgrading
BAML. Restart a running agent session to pick up a new install.

## BAML cancellation

BAML has structured cancellation built in. Use it instead of hand-rolled flags.

- `spawn { ... }` returns a `baml.future.Future`. `future.cancel()` fires the task's cancel token.
  The task, and every task it spawned, panics with `baml.panics.Cancelled` at its next
  checkpoint and unwinds. `defer` blocks still run.
- `baml.future.with_timeout(limit, () -> { ... })` runs a body under a deadline and throws
  `baml.errors.Timeout` when the limit passes. Prefer it for "run this for at most N seconds".
- `spawn with token { ... }` links a `baml.spawn.CancelToken` (`CancelToken.new()`,
  `token.cancel()`, `CancelToken.any([...])`) that you can fire from anywhere.
- `spawn with baml.spawn.Root.new() { ... }` detaches a task from its spawner's cancellation.
- `baml.future.race(futures)` settles with the first future and cancels the rest.
- A checkpoint is an `await` or an I/O call (including `baml.sys.sleep`). A loop that only
  computes, with no await or I/O, is never interrupted. Checked on toolchain 0.27.0: a
  10 s sleep under a 1 s `with_timeout` threw `Timeout` after 1 s, but
  `while (true) { i += 1; }` under the same timeout kept running until the process was killed.
- `future.cancel()` only requests cancellation. The future stays `Pending` until the task
  unwinds, so check `is_cancelled()` after awaiting, not right after calling `cancel()`.
- Look things up with `baml describe baml.spawn`, `baml describe baml.future`, and
  `baml describe baml.future.Future.cancel`.

## UI styling

Pages, dashboards and diagrams in this repo share one look: light, editorial and quiet, like
a research blog. White page, a serif for headings, a clean sans for everything else, grey
panels with thin grey lines, and colour only where it means something. The guide
(`page/workshop.src.html`) uses it. `page/examples/dashboard.html` is a small, complete
example to copy from: stat tiles, a diagram panel, a table and a button bar.

- **Always light.** No dark mode, and no gradients or glows. Background `#FFFFFF`, panels
  `#F9F9F9`, borders `#E6E6E4`.
- **Type.** Headings in a serif (`"Iowan Old Style", "Palatino Linotype", Georgia`), weight
  500 to 600. Body text and UI in Geist sans at 16px with 1.65 line height. Code, file names
  and values in Geist Mono. Small labels: 11px, uppercase, letter-spaced, grey `#969696`.
- **Text colours.** Ink `#1E1E1E` for headings and values, body `#282828`, muted `#6B6866`
  for secondary text.
- **Colour means something.** One accent, purple `#6D2EA3`, for "current" or "active". Pastel
  fills with a darker border and text of the same hue mark states: lime (`#F1F8DC` /
  `#B9D96A` / `#4D6414`) for new or done, yellow (`#FDF2C7` / `#E9C85A` / `#5A4300`) for
  waiting or highlighted, blue (`#E3F2FB` / `#83C8F0` / `#15577A`) for the user. Use red
  `#C0321F` only for errors.
- **Diagrams.** A grey panel with white nodes: 1.4px `#D4D4D2` border and 8px radius. Edges
  are 1.4px `#BDBDBB` lines with small arrowheads. Animate by revealing one part at a time,
  never by bouncing. Every figure gets a short caption that starts with "Figure N:".
- **Show, don't box.** Prefer a sequence diagram (lifelines and messages) or a replayed chat
  transcript over a row of numbered boxes. Use real values from real runs.
- **Space.** Generous: 72px or more above a section heading, 12px gaps between tiles, 16 to
  28px padding inside panels. Radii: 8px for nodes, 10 to 12px for panels, 999px for pills
  and buttons.
- **Tables.** No vertical lines. Headers are small uppercase labels. Numbers use
  `font-variant-numeric: tabular-nums`. Show status as a pill.

The core tokens, ready to paste:

```css
:root{color-scheme:light;
--bg:#FFFFFF;--panel:#F9F9F9;--raised:#F5F5F4;--rule:#E6E6E4;--node:#D4D4D2;--edge:#BDBDBB;
--ink:#1E1E1E;--body:#282828;--muted:#6B6866;--faint:#969696;--accent:#6D2EA3;
--blue:#E3F2FB;--blue-b:#83C8F0;--blue-t:#15577A;
--lime:#F1F8DC;--lime-b:#B9D96A;--lime-t:#4D6414;
--yellow:#FDF2C7;--yellow-b:#E9C85A;--yellow-t:#5A4300;
--code-bg:#F3F3F2;--ok:#3E7A2E;--bad:#C0321F;
--serif:"Iowan Old Style","Palatino Linotype",Georgia,serif;
--sans:"Geist",-apple-system,"Segoe UI",system-ui,sans-serif;
--mono:"Geist Mono",ui-monospace,Menlo,monospace}
body{background:var(--bg);color:var(--body);font:16px/1.65 var(--sans)}
h1,h2,h3{font-family:var(--serif);color:var(--ink);font-weight:600;letter-spacing:-.01em}
```

A stat tile and a diagram node, for example:

```html
<div class="stat"><div class="k">Saved tools</div><div class="v">5</div><div class="d">1 repaired</div></div>
<div class="node new"><b>run_code</b><small>tools.send_email</small></div>
```

```css
.stat{border:1px solid var(--rule);border-radius:10px;padding:16px 18px;background:var(--bg)}
.stat .k{font:500 11px/1 var(--sans);letter-spacing:.06em;text-transform:uppercase;color:var(--faint)}
.stat .v{font:500 30px/1.1 var(--sans);color:var(--ink);margin:10px 0 4px;font-variant-numeric:tabular-nums}
.node{border:1.4px solid var(--node);border-radius:8px;background:var(--bg);padding:10px 14px}
.node.new{background:var(--lime);border-color:var(--lime-b)}
.node.new b{color:var(--lime-t)}
```
