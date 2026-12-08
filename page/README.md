# Workshop guide

The workshop guide is one HTML page, built from `workshop.src.html`.

```sh
cd page
npm install
npm run build          # writes dist/workshop.html
open dist/workshop.html
```

## Editing

Edit `workshop.src.html`, then rebuild. It is plain HTML with two custom tags:

```html
<x-code lang="baml" file="baml_src/agent/agent.baml">
function run() -> int { 42 }
</x-code>

<x-term title="step-5-code-mode">
$ baml run -e 'compile_and_call()'
42
</x-term>
```

- `x-code` takes an optional `hl="2,5-7"` to put a background on those lines, to point the reader
  at what changed or matters.
- `x-code diff="1"` renders a diff: start each line with `+`, `-` or a space, at column 0.
- `<div class="transcript" id="...">` replays a chat one `.t` message at a time (`user`, `note`,
  `step` / `step edit` / `step ask`, `res ok|err|wait`, `reply`) when it scrolls into view.
- `x-code` is highlighted at build time with Shiki and the canonical BAML grammar
  (`@boundaryml/baml-grammar`). `lang` is `baml` (default), `js`, `toml`, `sh`, `sql`, or `text`.
- `x-term` lines starting with `$ ` are typed out when the terminal scrolls into view, lines
  starting with `# ` are notes, and the rest is output. Paste real output only.
- Headings `<h2 id="..."><span class="num">N</span>Title</h2>` and `h3` build the contents rail.
- The output must be ASCII: write `&eacute;`, `&rarr;`, and so on. The build fails otherwise.

Styling is light mode only (the page ignores the OS dark setting) and follows a research-blog look:
sans body text with serif headings, figures on pale grey rounded panels with white nodes and pastel fills, small
sans captions numbered "Figure N", and code on a light warm-grey surface. Links and code keywords use
BAML purple. The logos in `assets/` are unmodified files from BoundaryML/brand.

To preview locally after a build: `python3 -m http.server 8765 --directory dist`, then open
http://localhost:8765/workshop.html.

## Publishing

`dist/workshop.html` is self-contained. To update the Claude artifact, ask Claude to publish
`page/dist/workshop.html` to https://claude.ai/artifact/JtXZTcee7UsY6bFDF5iXNV (you need edit
access to it; ask the owner to share it with you).
