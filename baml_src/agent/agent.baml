// An agent is just a while loop: ask the model for an action, run it, feed the result back.

const MAX_STEPS = 16;

// The conversation, as the model sees it.
class UserTurn {
    kind: "user",
    text: string,
}

class ActionTurn {
    kind: "action",
    action: Action,
}

class ResultTurn {
    kind: "result",
    ok: bool,
    output: string,
}

type Turn = UserTurn | ActionTurn | ResultTurn;

function turn_role(t: Turn) -> "user" | "assistant" {
    match (t) {
        ActionTurn => "assistant",
        UserTurn | ResultTurn => "user",
    }
}

function turn_text(t: Turn) -> string {
    match (t) {
        let u: UserTurn => u.text,
        let a: ActionTurn => baml.json.stringify(a.action),
        let r: ResultTurn => if (r.ok) {
            `Result: ${r.output}`
        } else {
            `Error: ${r.output}`
        },
    }
}

// What the model's code can call: built-ins as host.*, in full, and saved tools as tools.*,
// one line each. Their docs and classes stay out of the prompt until host.describe asks.
function prompt_api(tools: Toolbox) -> string {
    let saved = tools.functions().map((f) -> {
        let sig = reflect.signature(f);
        `tools.${signature_line(sig)}  // ${summary(sig.docstring ?? "")}`
    });
    let learned = if (saved) {
        saved.join("\n")
    } else {
        "(no saved tools yet)"
    };
    `Built-in tools:\n\n${api_text("host", builtin_tools())}\n\nSaved tools (host.describe("tools.<name>") shows one in full):\n\n${learned}`
}

// Runs the loop until the model replies. Every action and result is appended to `history`.
function run_agent(history: Turn[], emit: (UiEvent) -> void) -> void {
    //# Load the tools the agent has saved so far
    let tools = Toolbox.load();
    let step = 0;
    while (step < MAX_STEPS) {
        step += 1;
        //# Ask the model for the next action
        emit(Status {
            kind: "status",
            text: `thinking (step ${step})`,
        });
        let action = NextStep(history, prompt_api(tools)).action;
        history.push(ActionTurn {
            kind: "action",
            action: action,
        });
        //# Run it, or finish with the reply
        if let reply: Reply = action {
            emit(AssistantReply {
                kind: "reply",
                text: reply.message,
            });
            return;
        }
        let id = `step-${step}`;
        if let code: RunCode = action {
            emit(CodeStarted {
                kind: "code",
                id: id,
                why: code.why,
                code: code.code,
            });
            emit(Status {
                kind: "status",
                text: "running code",
            });
            let (let ok, let output) = (
                true,
                run_code(code.code, tools = tools.package),
            ) catch_all (e) {
                _ => (false, e.to_string()),
            };
            history.push(ResultTurn {
                kind: "result",
                ok: ok,
                output: output,
            });
            emit(CodeFinished {
                kind: "code_result",
                id: id,
                ok: ok,
                output: output,
            });
        }
        if let create: CreateTool = action {
            //# Save a new tool; it is callable from the very next step
            emit(ToolCall {
                kind: "tool_call",
                id: id,
                name: "create_tool",
                args: { "name": create.name },
            });
            let saved = save_tool(create.name, create.code) catch_all (e) {
                _ => {
                    let reason = `tool not saved: ${e}`;
                    history.push(ResultTurn {
                        kind: "result",
                        ok: false,
                        output: reason,
                    });
                    emit(ToolResult {
                        kind: "tool_result",
                        id: id,
                        ok: false,
                        output: reason,
                    });
                    continue;
                },
            };
            emit(ToolResult {
                kind: "tool_result",
                id: id,
                ok: true,
                output: `saved ${saved.signature}`,
            });
            tools = Toolbox.load();
            history.push(ResultTurn {
                kind: "result",
                ok: true,
                output: `saved. Call it as tools.${saved.signature}`,
            });
            emit(ToolSaved {
                kind: "tool_saved",
                name: saved.name,
                signature: saved.signature,
                description: saved.description,
                code: create.code,
            });
        }
    }
    emit(Failure {
        kind: "error",
        message: `gave up after ${MAX_STEPS} steps`,
    });
}
