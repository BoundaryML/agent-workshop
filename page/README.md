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

- `x-code` is highlighted at build time with Shiki and the canonical BAML grammar
  (`@boundaryml/baml-grammar`). `lang` is `baml` (default), `js`, `toml`, `sh`, `sql`, or `text`.
- `x-term` lines starting with `$ ` are typed out when the terminal scrolls into view, lines
  starting with `# ` are notes, and the rest is output. Paste real output only.
- Headings `<h2 id="..."><span class="num">N</span>Title</h2>` and `h3` build the contents rail.
- The output must be ASCII: write `&eacute;`, `&rarr;`, and so on. The build fails otherwise.

Styling follows the BoundaryML brand, BAML lane (Clover scale, Lexend, Geist, Geist Pixel
Square). The logos in `assets/` are unmodified files from BoundaryML/brand.

## Publishing

`dist/workshop.html` is self-contained. To update the Claude artifact, ask Claude to publish
`page/dist/workshop.html` to https://claude.ai/artifact/JtXZTcee7UsY6bFDF5iXNV (you need edit
access to it; ask the owner to share it with you).
