// Tool listings for the UI and the prompt, built from each function's own signature and `///` docs.

// The tools every program can call as host.*. A function, not a const: search reads it.
function builtin_tools() -> reflect.AnyFunction[] {
    [http_request, secret, request_secret, search, describe]
}

class ToolInfo {
    name: string,
    signature: string,
    description: string,
    origin: "builtin" | "agent",
    needs_approval: bool,
}

// `clip(text: string, max: int) -> string`
function signature_line(sig: reflect.Signature) -> string {
    let params = sig.args.map((a) -> { `${a.name}: ${a.type}` });
    let optional = sig.opts.values().collect().map((a) -> {
        `${a.name}: ${a.type} = ...`
    });
    `${sig.name ?? "?"}(${params.concat(optional).join(", ")}) -> ${sig.returns}`
}

function tool_info(f: reflect.AnyFunction, origin: "builtin" | "agent") -> ToolInfo {
    let sig = reflect.signature(f);
    ToolInfo {
        name: sig.name ?? "?",
        signature: signature_line(sig),
        description: sig.docstring ?? "",
        origin: origin,
        needs_approval: false,
    }
}

function list_tools() -> ToolInfo[] {
    let builtin = builtin_tools().map((f) -> { tool_info(f, "builtin") });
    let approvals = Approvals.load();
    let learned = Toolbox.load().functions().map((f) -> {
        let info = tool_info(f, "agent");
        info.needs_approval = approvals.required(info.name);
        info
    });
    builtin.concat(learned)
}

test "builtin tools describe themselves" {
    let first = builtin_tools().map((f) -> { tool_info(f, "builtin") })[0];
    assert.contains(first.signature, "http_request(url: string, ");
    assert.contains(first.description, "HTTP request")
}

// Strips `T[]` and `T?` down to T.
function element_type(t: reflect.Type) -> reflect.Type {
    if let arr: reflect.Array = t.as_array() {
        return element_type(arr.element_type());
    }
    if let u: reflect.Union = t.as_union() {
        let members = u.member_types().filter((m) -> { m.to_string() != "null" });
        if (members.length() == 1) {
            return element_type(members[0]);
        }
    }
    t
}

function render_class(alias: string, c: reflect.Class) -> string {
    let fields = c.fields().map((f) -> { `    ${f.name}: ${f.type},` });
    `class ${alias}.${c.name()} {\n${fields.join("\n")}\n}`
}

// Which package a returned class lives in. Saved tools often return host classes, such as
// host.HttpResult; only a class declared in one of `sources` belongs to `alias`.
function class_owner(alias: string, name: string, sources: string[]) -> string {
    let declared = baml.regex.new(`\\bclass\\s+${name}\\b`);
    if (alias == "host" || sources.filter((s) -> { declared.has_match(s) }).length() > 0) {
        alias
    } else {
        "host"
    }
}

// A package's API as BAML declarations for the prompt: each function, then the classes it returns.
// `sources` is the package's source code, to tell its own classes from host ones.
function api_text(alias: string, fns: reflect.AnyFunction[], sources: string[] = []) -> string {
    let sigs = fns.map((f) -> { reflect.signature(f) });
    let functions = sigs.map((sig) -> {
        `/// ${sig.docstring ?? ""}\nfunction ${alias}.${signature_line(sig)}`
    });
    let seen: string[] = [];
    let classes: string[] = [];
    for (let sig in sigs) {
        if let c: reflect.Class = element_type(sig.returns).as_class() {
            if (!seen.includes(c.name())) {
                seen.push(c.name());
                classes.push(render_class(class_owner(alias, c.name(), sources), c));
            }
        }
    }
    [...functions, ...classes].join("\n\n")
}

test "a saved tool's host classes are named host.*" {
    let source = `
        /// Fetches a page.
        function page(url: string) -> host.HttpResult {
            host.http_request(url)
        }
    `;
    let box = Toolbox.compile({ "page": source });
    let text = api_text("tools", box.functions(), sources = [source]);
    assert.contains(text, "class host.HttpResult {");
    assert.equal(
        class_owner("tools", "Story", ["class Story { id: int }"]),
        "tools",
    )
}
