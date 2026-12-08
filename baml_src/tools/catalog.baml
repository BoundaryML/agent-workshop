// The tool list the UI shows, built from each function's own signature and `///` docs.

const BUILTIN_TOOLS: reflect.AnyFunction[] = [http_request];

class ToolInfo {
    name: string,
    signature: string,
    description: string,
    origin: "builtin" | "agent",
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
    }
}

function list_tools() -> ToolInfo[] {
    BUILTIN_TOOLS.map((f) -> { tool_info(f, "builtin") })
}

test "builtin tools describe themselves" {
    let first = list_tools()[0];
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

function render_class(c: reflect.Class) -> string {
    let fields = c.fields().map((f) -> { `    ${f.name}: ${f.type},` });
    `class host.${c.name()} {\n${fields.join("\n")}\n}`
}

// The host API as BAML declarations, for the prompt: every tool and the classes it returns.
function host_api() -> string {
    let sigs = BUILTIN_TOOLS.map((f) -> { reflect.signature(f) });
    let functions = sigs.map((sig) -> {
        `/// ${sig.docstring ?? ""}\nfunction host.${signature_line(sig)}`
    });
    let seen: string[] = [];
    let classes: string[] = [];
    for (let sig in sigs) {
        if let c: reflect.Class = element_type(sig.returns).as_class() {
            if (!seen.includes(c.name())) {
                seen.push(c.name());
                classes.push(render_class(c));
            }
        }
    }
    `${functions.join("\n\n")}\n\n${classes.join("\n\n")}`
}
