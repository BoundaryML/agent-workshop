// Builds dist/workshop.html from workshop.src.html.
//
// Custom tags in the source:
//   <x-code lang="baml|js|toml|sh|sql|text" file="path">raw code</x-code>
//       highlighted at build time with Shiki and the canonical BAML grammar
//   <x-term title="...">lines</x-term>
//       "$ cmd" lines are typed by the page's script, "# ..." lines are notes, the rest is output
//   {{PIXEL_FONT}} {{LOGO_BLACK}} {{LOGO_WHITE}} {{TOC}}
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import baml from "@boundaryml/baml-grammar";
import { createHighlighter } from "shiki";

const here = dirname(fileURLToPath(import.meta.url));
const require = createRequire(import.meta.url);

// BoundaryML brand, BAML lane: the Clover scale on a dark code surface.
const theme = {
  name: "baml-brand",
  type: "dark",
  colors: { "editor.background": "#260B3D", "editor.foreground": "#FFFFFF" },
  tokenColors: [
    { settings: { foreground: "#FFFFFF" } },
    { scope: ["comment", "punctuation.definition.comment"], settings: { foreground: "#ABABA6", fontStyle: "italic" } },
    { scope: ["string", "punctuation.definition.string"], settings: { foreground: "#E4D1FF" } },
    {
      scope: ["constant.character.escape", "punctuation.section.interpolation", "punctuation.section.template"],
      settings: { foreground: "#CAAAF2" },
    },
    {
      scope: ["keyword", "storage", "keyword.declaration", "keyword.control", "variable.language.self"],
      settings: { foreground: "#CAAAF2" },
    },
    { scope: ["keyword.operator", "punctuation"], settings: { foreground: "#D6D6D2" } },
    { scope: ["entity.name.function", "support.function"], settings: { foreground: "#FFFFFF", fontStyle: "bold" } },
    {
      scope: ["entity.name.type", "support.type", "support.class", "entity.name.class"],
      settings: { foreground: "#B484EA" },
    },
    {
      scope: ["constant.numeric", "constant.language", "variable.other.enummember"],
      settings: { foreground: "#CAAAF2" },
    },
    {
      scope: ["variable.parameter", "storage.type.annotation", "meta.attribute"],
      settings: { foreground: "#F1E9FF" },
    },
    { scope: ["support.other.namespace"], settings: { foreground: "#E4D1FF" } },
  ],
};

const LANGS = { baml: "baml", js: "javascript", toml: "toml", sh: "shellscript", sql: "sql", text: "text" };

const escapeHtml = (s) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const attrsOf = (s) => Object.fromEntries([...s.matchAll(/(\w+)="([^"]*)"/g)].map((m) => [m[1], m[2]]));

function dedent(block) {
  const lines = block.replace(/^\n+|\s+$/g, "").split("\n");
  const pad = Math.min(...lines.filter((l) => l.trim()).map((l) => l.length - l.trimStart().length));
  return lines.map((l) => l.slice(pad)).join("\n");
}

function highlight(highlighter, code, lang) {
  const lines = highlighter.codeToTokensBase(code, { lang: LANGS[lang] ?? "text", theme: "baml-brand" });
  return lines
    .map((line) =>
      line
        .map((t) => {
          const style = [`color:${t.color}`];
          if (t.fontStyle & 1) style.push("font-style:italic");
          if (t.fontStyle & 2) style.push("font-weight:600");
          return `<span style="${style.join(";")}">${escapeHtml(t.content)}</span>`;
        })
        .join(""),
    )
    .join("\n");
}

function codeBlock(highlighter, attrs, body) {
  const a = attrsOf(attrs);
  const head = a.file ? `<div class="code-file">${escapeHtml(a.file)}</div>` : "";
  const code = highlight(highlighter, dedent(body), a.lang ?? "baml");
  const cls = a.lang === "text" ? "code prose" : "code";
  return `<figure class="${cls}">${head}<pre><code>${code}</code></pre></figure>`;
}

function termBlock(attrs, body) {
  const a = attrsOf(attrs);
  const lines = dedent(body)
    .split("\n")
    .map((raw) => {
      if (raw.startsWith("$ ")) {
        return `<span class="l cmd"><span class="p">$</span> <span class="t">${escapeHtml(raw.slice(2))}</span></span>`;
      }
      if (raw.startsWith("# ")) return `<span class="l note">${escapeHtml(raw)}</span>`;
      return `<span class="l out">${escapeHtml(raw) || " "}</span>`;
    });
  const title = escapeHtml(a.title ?? "Terminal");
  return (
    `<div class="term" data-term><div class="term-bar"><span class="term-title">${title}</span>` +
    `<button type="button" class="replay">Run again</button></div><pre>${lines.join("")}</pre></div>`
  );
}

// The contents rail, from every numbered h2 and h3.
function toc(src) {
  const items = [...src.matchAll(/<h([23]) id="([^"]+)"><span class="num">([^<]+)<\/span>([^<]+)<\/h\1>/g)];
  const link = (id, num, title) =>
    `<a href="#${id}" data-id="${id}"><span class="tn">${num}</span>${title.trim()}</a>`;
  let out = '<ol class="toc">';
  let openSub = false;
  items.forEach(([, level, id, num, title], i) => {
    if (level === "2") {
      if (openSub) out += "</ol></li>";
      else if (i) out += "</li>";
      openSub = false;
      out += `<li>${link(id, num, title)}`;
    } else {
      if (!openSub) out += '<ol class="sub">';
      openSub = true;
      out += `<li>${link(id, num, title)}</li>`;
    }
  });
  return `${out}${openSub ? "</ol></li>" : "</li>"}</ol>`;
}

const highlighter = await createHighlighter({
  langs: [baml, "javascript", "toml", "shellscript", "sql"],
  themes: [theme],
});

let src = readFileSync(join(here, "workshop.src.html"), "utf8");
src = src.replace(/<x-code([^>]*)>([\s\S]*?)<\/x-code>/g, (_, attrs, body) => codeBlock(highlighter, attrs, body));
src = src.replace(/<x-term([^>]*)>([\s\S]*?)<\/x-term>/g, (_, attrs, body) => termBlock(attrs, body));

// geist exports no font files, so resolve its entry point and walk to dist/fonts.
const geistDist = dirname(require.resolve("geist/font"));
const font = readFileSync(join(geistDist, "fonts/geist-pixel/GeistPixel-Square.woff2"));
const svg = (name) => `data:image/svg+xml;base64,${readFileSync(join(here, "assets", name)).toString("base64")}`;
src = src
  .replace("{{PIXEL_FONT}}", font.toString("base64"))
  .replaceAll("{{LOGO_BLACK}}", svg("baml-logomark-black.svg"))
  .replaceAll("{{LOGO_WHITE}}", svg("baml-logomark-white.svg"));
src = src.replace("{{TOC}}", toc(src));

// Authored text stays typeable: use HTML entities for anything else.
const odd = [...new Set(src.match(/[^\x00-\x7e]/g) ?? [])];
if (odd.length) {
  console.error(`non-ASCII characters in output: ${odd.join(" ")}`);
  process.exit(1);
}

mkdirSync(join(here, "dist"), { recursive: true });
writeFileSync(join(here, "dist/workshop.html"), src);
console.log(`wrote dist/workshop.html (${src.length} bytes)`);
