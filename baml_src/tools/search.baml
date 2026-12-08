// Search and describe: the agent looks tools up instead of reading all of them in its prompt.
// The catalog holds the built-in tools, the saved tools, and the HTTP APIs this server hosts.

// The most results one search returns.
const MAX_HITS = 10;

// How long `baml describe` may take for a standard-library path.
const DESCRIBE_TIMEOUT_SECONDS = 20;

// An HTTP API this server hosts. The agent has no other way to learn it exists.
class ServiceDoc {
    path: string,
    description: string,
    declaration: string,
}

const SERVICES: ServiceDoc[] = [
    ServiceDoc {
        path: "mail.send",
        description: "Sends an email through the workshop's fake mail API. Nothing is delivered: the mail goes to .data/outbox.jsonl. Needs no key.",
        declaration: `
            // Sends an email through the workshop's fake mail API. Needs no key.
            // Nothing is delivered: the mail goes to .data/outbox.jsonl.
            POST http://127.0.0.1:4321/mail/send
            content-type: application/json
            {"to": string, "subject": string, "body": string}

            200 {"status": "sent", "to": string}
            400 {"error": string, "message": string}  // message says what to fix
        `,
    },
];

// One thing the agent can call, as search and describe see it.
class CatalogEntry {
    path: string,
    kind: "host" | "tool" | "api",
    description: string,
    declaration: string,
}

class SearchHit {
    path: string,
    kind: "host" | "tool" | "api",
    description: string,
    score: int,
}

class UnknownTarget {
    target: string,

    implements baml.ToString {
        function to_string(self) -> string {
            `nothing named ${self.target}; try host.search(...) first`
        }
    }
}

// The first line of a doc comment.
function summary(doc: string) -> string {
    doc.split("\n").at(0) ?? ""
}

function function_entry(
    alias: "host" | "tools",
    f: reflect.AnyFunction,
    sources: string[],
) -> CatalogEntry {
    let sig = reflect.signature(f);
    CatalogEntry {
        path: `${alias}.${sig.name ?? "?"}`,
        kind: if (alias == "host") { "host" } else { "tool" },
        description: summary(sig.docstring ?? ""),
        declaration: api_text(alias, [f], sources = sources),
    }
}

// Everything the agent's code can call, with `box` as the saved tools.
function catalog(box: Toolbox) -> CatalogEntry[] {
    let sources = box.sources.values().collect();
    let host = builtin_tools().map((f) -> { function_entry("host", f, []) });
    let tools = box.functions().map((f) -> {
        function_entry("tools", f, sources)
    });
    let apis = SERVICES.map((s) -> {
        CatalogEntry {
            path: s.path,
            kind: "api",
            description: s.description,
            declaration: s.declaration,
        }
    });
    [...host, ...tools, ...apis]
}

// A path segment this short ("fs") is too common to match inside a word.
const MIN_SEGMENT = 4;

// Each word scores 3 if it names the path ("email" names mail.send) and 1 if it's only in
// the description.
function score(entry: CatalogEntry, words: string[]) -> int {
    let path = entry.path.to_lower_case();
    let segments = path.split(".").filter((p) -> { p.length() >= MIN_SEGMENT });
    let text = entry.description.to_lower_case();
    words.reduce(
        (total, w) -> {
            if (path.includes(w) || segments.some((p) -> { w.includes(p) })) {
                total + 3
            } else if (text.includes(w)) {
                total + 1
            } else {
                total
            }
        },
        0,
    )
}

function search_catalog(entries: CatalogEntry[], query: string) -> SearchHit[] {
    let words = query.to_lower_case().split(" ").filter((w) -> {
        w.length() > 0
    });
    let hits = entries
        .map((e) -> {
            SearchHit {
                path: e.path,
                kind: e.kind,
                description: e.description,
                score: score(e, words),
            }
        })
        .filter((h) -> { h.score > 0 || words.length() == 0 });
    hits.sort_by_key((h) -> { 0 - h.score }).slice(0, MAX_HITS)
}

// A path, a bare name, or a whole namespace ("host", "tools", "mail").
function describe_catalog(entries: CatalogEntry[], target: string) -> string throws UnknownTarget {
    let found = entries.filter((e) -> {
        e.path == target || e.path.split(".").at(1) == target || e.path.starts_with(`${target}.`)
    });
    if (!found) {
        throw UnknownTarget { target: target };
    }
    found.map((e) -> { e.declaration }).join("\n\n")
}

// Standard-library docs from the toolchain's own `baml describe`.
function stdlib_docs(target: string) -> string {
    let out = baml.sys.run(
        "baml",
        args = [
            "--agent-skill-check",
            "off",
            "describe",
            target,
            "--limit",
            "120",
        ],
        timeout = baml.time.Duration.from_seconds(DESCRIBE_TIMEOUT_SECONDS),
        capture_output = true,
    );
    let text = out.stdout.to_string().trim();
    if (out.exit_code != 0 || !text) {
        throw UnknownTarget { target: target };
    }
    text
}

/// Finds tools and APIs by keyword: built-in tools, saved tools, and the HTTP APIs this
/// server hosts (like mail). Search before you write a tool or call an outside service.
/// Returns the best matches, each with its path and a one-line description.
function search(query: string) -> SearchHit[] {
    search_catalog(catalog(Toolbox.load()), query)
}

/// Returns the full declaration of a tool or API by path ("tools.send_email", "mail.send"),
/// or of everything under "host", "tools" or "mail". Any standard-library path ("baml.fs",
/// "baml.http.fetch") returns its real docs. Use it before calling something you haven't used.
function describe(target: string) -> string {
    if (target == "baml" || target.starts_with("baml.") || target.starts_with("reflect.")) {
        return stdlib_docs(target);
    }
    describe_catalog(catalog(Toolbox.load()), target)
}

test "search ranks a path match above a description match" {
    let box = Toolbox.compile({ "send_email": `
        /// Sends an email through the mail API.
        function send_email(to: string) -> string {
            to
        }
    ` });
    let hits = search_catalog(catalog(box), "email");
    assert.equal(hits.map((h) -> { h.path }).slice(0, 2), [
        "tools.send_email",
        "mail.send",
    ])
}

test "search finds the mail API with no saved tools" {
    let hits = search_catalog(catalog(Toolbox.compile({})), "send email");
    assert.equal(hits.at(0)?.path, "mail.send")
}

test "describe renders a namespace, a path and a bare name" {
    let entries = catalog(Toolbox.compile({}));
    assert.contains(
        describe_catalog(entries, "mail"),
        "POST http://127.0.0.1:4321/mail/send",
    );
    assert.contains(
        describe_catalog(entries, "host.http_request"),
        "function host.http_request(",
    );
    assert.contains(
        describe_catalog(entries, "http_request"),
        "class host.HttpResult {",
    )
}

test "describe throws on an unknown target" {
    let reason = describe_catalog(catalog(Toolbox.compile({})), "slack.post") catch (e) {
        UnknownTarget => e.to_string(),
    };
    assert.equal(
        reason,
        "nothing named slack.post; try host.search(...) first",
    )
}

test "describe reads standard-library docs" {
    assert.contains(describe("baml.fs.exists"), "exists")
}
