// Approvals: some saved tools must not run until the user says yes. Which ones is the
// approvals metadata, kept in one JSON file and set from the Tools panel.

const APPROVALS_FILE = ".data/approvals.json";

class Approvals {
    // Saved tools that need the user's approval before a program may call them.
    tools: string[],

    function load() -> Approvals {
        if (!baml.fs.exists(APPROVALS_FILE)) {
            return Approvals { tools: [] };
        }
        baml.json.decode<Approvals>(baml.fs.read(APPROVALS_FILE))
    }

    function required(self, name: string) -> bool {
        self.tools.includes(name)
    }

    function set(self, name: string, required: bool) -> Approvals {
        let tools = self.tools.filter((t) -> { t != name });
        if (required) {
            tools.push(name);
        }
        let next = Approvals { tools: tools };
        baml.fs.mkdir(".data", baml.fs.MkdirOptions { recursive: true });
        baml.fs.write_atomic(
            APPROVALS_FILE,
            baml.json.stringify(next, indent = 2).to_utf8(),
        );
        next
    }
}

// A run_code step that is waiting for the user. It is saved with the chat, so the
// server can restart in between and the answer still finds it.
class PendingApproval {
    id: string,
    code: RunCode,
    tools: string[],
}

// `callee(` in `source`, as a whole word.
function calls(source: string, callee: string) -> bool {
    baml.regex.new(`\\b${callee}\\s*\\(`).has_match(source)
}

// The saved tools a program calls: `tools.<name>(` in its source, then the tools those
// tools call by bare name, and so on.
function tools_called(source: string, box: Toolbox) -> string[] {
    let names = box.sources.keys().collect();
    let found = names.filter((n) -> { calls(source, `tools\\.${n}`) });
    let i = 0;
    while (i < found.length()) {
        let body = box.sources.get(found[i]) ?? "";
        for (let n in names) {
            if (!found.includes(n) && calls(body, n)) {
                found.push(n);
            }
        }
        i += 1;
    }
    found
}

// The tools in `source` that the user must approve first. Empty means it can run now.
function needs_approval(source: string, box: Toolbox, approvals: Approvals) -> string[] {
    tools_called(source, box).filter((n) -> { approvals.required(n) })
}

// The user's answer to a paused step becomes that step's result.
function resolve_approval(
    pending: PendingApproval,
    approved: bool,
    emit: (UiEvent) -> void,
) -> ResultTurn {
    if (approved) {
        return code_step(pending.id, pending.code, Toolbox.load(), emit);
    }
    let calls = pending.tools.map((t) -> { `tools.${t}` }).join(", ");
    let reason = `the user denied this run, which calls ${calls}. Nothing ran.`;
    emit(ToolResult {
        kind: "tool_result",
        id: pending.id,
        ok: false,
        output: reason,
    });
    ResultTurn {
        kind: "result",
        ok: false,
        output: reason,
    }
}

test "a program's tool calls are found directly and through other tools" {
    let box = Toolbox.compile({
        "send_email": `
            /// Sends an email.
            function send_email(to: string) -> string {
                to
            }
        `,
        "email_top_story": `
            /// Emails the top story.
            function email_top_story(to: string) -> string {
                send_email(to)
            }
        `,
        "weather": `
            /// The weather.
            function weather() -> string {
                "sunny"
            }
        `,
    });
    assert.equal(
        tools_called("function run() -> string { tools.weather() }", box),
        ["weather"],
    );
    let found = tools_called(
        "function run() -> string { tools.email_top_story(\"a\") }",
        box,
    );
    assert.equal(found.sort_by_key((n) -> { n }), [
        "email_top_story",
        "send_email",
    ]);
    let approvals = Approvals {
        tools: ["send_email"],
    };
    assert.equal(
        needs_approval(
            "function run() -> string { tools.email_top_story(\"a\") }",
            box,
            approvals,
        ),
        ["send_email"],
    );
    assert.equal(
        needs_approval(
            "function run() -> string { tools.weather() }",
            box,
            approvals,
        ),
        [],
    )
}

test "denying a paused step tells the model nothing ran" {
    let pending = PendingApproval {
        id: "step-2",
        code: RunCode {
            kind: "run_code",
            why: "send it",
            code: "function run() -> string { tools.send_email(\"a\") }",
        },
        tools: ["send_email"],
    };
    let result = resolve_approval(pending, false, (ev) -> { null });
    assert.equal(result.ok, false);
    assert.equal(
        result.output,
        "the user denied this run, which calls tools.send_email. Nothing ran.",
    )
}
