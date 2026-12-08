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
