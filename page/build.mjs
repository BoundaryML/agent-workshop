// Builds dist/workshop.html from workshop.src.html.
//
// Custom tags in the source:
//   <x-code lang="baml|js|toml|sh|sql|text" file="path" hl="2,5-7">raw code</x-code>
//   <x-code diff="1">: each line starts with "+", "-" or " "; lines get add/del classes.
//       highlighted at build time with Shiki and the canonical BAML grammar; hl lines get a background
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

// Light code theme on a warm-grey surface (#F3F3F2), BAML purple for keywords.
const theme = {
  name: "baml-brand",
  type: "light",
  colors: { "editor.background": "#F3F3F2", "editor.foreground": "#282828" },
  tokenColors: [
    { settings: { foreground: "#282828" } },
    { scope: ["comment", "punctuation.definition.comment"], settings: { foreground: "#8A8784", fontStyle: "italic" } },
    { scope: ["string", "punctuation.definition.string"], settings: { foreground: "#3D7A4A" } },
    {
      scope: ["constant.character.escape", "punctuation.section.interpolation", "punctuation.section.template"],
      settings: { foreground: "#AF3A03" },
    },
    {
      scope: ["keyword", "storage", "keyword.declaration", "keyword.control", "variable.language.self"],
      settings: { foreground: "#6D2EA3" },
    },
    { scope: ["keyword.operator", "punctuation"], settings: { foreground: "#6B6866" } },
    { scope: ["entity.name.function", "support.function"], settings: { foreground: "#1E1E1E", fontStyle: "bold" } },
    {
      scope: ["entity.name.type", "support.type", "support.class", "entity.name.class"],
      settings: { foreground: "#0E6BA8" },
    },
    {
      scope: ["constant.numeric", "constant.language", "variable.other.enummember"],
      settings: { foreground: "#AF3A03" },
    },
    {
      scope: ["variable.parameter", "storage.type.annotation", "meta.attribute"],
      settings: { foreground: "#8F3F71" },
    },
    { scope: ["support.other.namespace"], settings: { foreground: "#0E6BA8" } },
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

// "2,5-7" -> Set {2, 5, 6, 7}: 1-based line numbers to highlight.
function lineSet(spec) {
  const out = new Set();
  for (const part of (spec ?? "").split(",").filter(Boolean)) {
    const [a, b] = part.split("-").map(Number);
    for (let i = a; i <= (b ?? a); i++) out.add(i);
  }
  return out;
}

// One <span class="ln"> per line, so lines can be highlighted with a background.
function highlight(highlighter, code, lang, hl = new Set(), marks = []) {
  const lines = highlighter.codeToTokensBase(code, { lang: LANGS[lang] ?? "text", theme: "baml-brand" });
  return lines
    .map((line, i) => {
      const body = line
        .map((t) => {
          const style = [`color:${t.color}`];
          if (t.fontStyle & 1) style.push("font-style:italic");
          if (t.fontStyle & 2) style.push("font-weight:600");
          return `<span style="${style.join(";")}">${escapeHtml(t.content)}</span>`;
        })
        .join("");
      const mark = { "+": " add", "-": " del" }[marks[i]] ?? "";
      return `<span class="ln${hl.has(i + 1) ? " hl" : ""}${mark}">${body || " "}</span>`;
    })
    .join("");
}

function codeBlock(highlighter, attrs, body) {
  const a = attrsOf(attrs);
  const head = a.file ? `<div class="code-file">${escapeHtml(a.file)}</div>` : "";
  const hl = lineSet(a.hl);
  let text = dedent(body);
  let marks = [];
  if (a.diff) {
    const lines = text.split("\n");
    marks = lines.map((l) => l[0]);
    text = lines.map((l) => l.slice(1)).join("\n");
  }
  const code = highlight(highlighter, text, a.lang ?? "baml", hl, marks);
  const prose = a.lang === "text" ? " prose" : "";
  return `<figure class="code${prose}${hl.size ? " has-hl" : ""}${a.diff ? " diff" : ""}">${head}<pre><code>${code}</code></pre></figure>`;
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
