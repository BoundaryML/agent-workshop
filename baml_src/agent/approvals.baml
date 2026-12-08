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

// A run_code step that is waiting for the user: to approve a tool, or to enter a secret.
// It is saved with the chat, so the server can restart in between and the answer still
// finds it.
class PendingApproval {
    id: string,
    code: RunCode,
    // Saved tools waiting for the user's approval.
    tools: string[],
    // Secrets the user hasn't entered yet (see secrets.baml).
    secrets: string[]?,
    // The user already approved this step's tools.
    approved: bool?,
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

// Checks a program before it runs, and returns the step to pause on: first the tools that
// need the user's approval, then the secrets the user hasn't entered or the program asks to
// enter again. `entered` are the secrets the user just entered for this step. Null means run it now.
function gate(
    id: string,
    code: RunCode,
    box: Toolbox,
    approved: bool,
    entered: string[],
    emit: (UiEvent) -> void,
) -> PendingApproval? {
    if (!approved) {
        let gated = needs_approval(code.code, box, Approvals.load());
        if (gated.length() > 0) {
            emit(ApprovalRequested {
                kind: "approval",
                id: id,
                why: code.why,
                code: code.code,
                tools: gated,
            });
            return PendingApproval {
                id: id,
                code: code,
                tools: gated,
            };
        }
    }
    let saved = Secrets.load();
    let ask = missing_secrets(code.code, box, saved);
    for (let n in secrets_requested(code.code)) {
        if (!entered.includes(n) && !ask.includes(n)) {
            ask.push(n);
        }
    }
    if (ask.length() > 0) {
        emit(secret_request(id, code, ask, saved));
        return PendingApproval {
            id: id,
            code: code,
            tools: [],
            secrets: ask,
            approved: approved,
        };
    }
    null
}

// The user's answer to a paused step. Yes runs it, unless it has to pause again (approved,
// but a secret is still missing). No becomes the step's result.
function resolve_approval(
    pending: PendingApproval,
    approved: bool,
    emit: (UiEvent) -> void,
) -> ResultTurn | PendingApproval {
    if (approved) {
        let box = Toolbox.load();
        let tools_ok = (pending.approved ?? false) || pending.tools.length() > 0;
        let entered = pending.secrets ?? [];
        if let again: PendingApproval = gate(
            pending.id,
            pending.code,
            box,
            tools_ok,
            entered,
            emit,
        ) {
            return again;
        }
        return code_step(pending.id, pending.code, box, emit);
    }
    let secrets = pending.secrets ?? [];
    let calls = pending.tools.map((t) -> { `tools.${t}` }).join(", ");
    let reason = if (secrets.length() > 0) {
        `the user didn't enter ${secrets.join(", ")}. Nothing ran.`
    } else {
        `the user denied this run, which calls ${calls}. Nothing ran.`
    };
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
    match (result) {
        let r: ResultTurn => {
            assert.equal(r.ok, false);
            assert.equal(
                r.output,
                "the user denied this run, which calls tools.send_email. Nothing ran.",
            )
        },
        PendingApproval => assert.equal("paused again", "a result"),
    }
}
