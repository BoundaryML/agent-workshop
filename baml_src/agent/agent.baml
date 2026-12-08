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

// run_code: compile and run the model's program, report its result.
function code_step(
    id: string,
    code: RunCode,
    tools: Toolbox,
    emit: (UiEvent) -> void,
) -> ResultTurn {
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
    let result = ResultTurn {
        kind: "result",
        ok: true,
        output: run_code(code.code, tools = tools.package),
    } catch_all (e) {
        _ => ResultTurn {
            kind: "result",
            ok: false,
            output: e.to_string(),
        },
    };
    emit(CodeFinished {
        kind: "code_result",
        id: id,
        ok: result.ok,
        output: result.output,
    });
    result
}

// create_tool: validate and save the tool; it is callable from the very next step.
function tool_step(id: string, create: CreateTool, emit: (UiEvent) -> void) -> ResultTurn {
    emit(ToolCall {
        kind: "tool_call",
        id: id,
        name: "create_tool",
        args: { "name": create.name },
    });
    let saved = save_tool(create.name, create.code) catch_all (e) {
        _ => {
            let reason = `tool not saved: ${e}`;
            emit(ToolResult {
                kind: "tool_result",
                id: id,
                ok: false,
                output: reason,
            });
            return ResultTurn {
                kind: "result",
                ok: false,
                output: reason,
            };
        },
    };
    emit(ToolResult {
        kind: "tool_result",
        id: id,
        ok: true,
        output: `saved ${saved.signature}`,
    });
    emit(ToolSaved {
        kind: "tool_saved",
        name: saved.name,
        signature: saved.signature,
        description: saved.description,
        code: create.code,
    });
    ResultTurn {
        kind: "result",
        ok: true,
        output: `saved. Call it as tools.${saved.signature}`,
    }
}

// Runs the loop until the model replies. Every action and result is appended to `history`.
// Returns the step it paused on, if it needs the user's approval to go on.
function run_agent(history: Turn[], emit: (UiEvent) -> void) -> PendingApproval? {
    //# Load the tools the agent has saved so far, and which ones need approval
    let tools = Toolbox.load();
    let approvals = Approvals.load();
    for (let step in baml.iter.Range.new(1, MAX_STEPS + 1)) {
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
        //# Run the action and feed its result back, or finish with the reply
        let id = `step-${step}`;
        let result = match (action) {
            let reply: Reply => {
                emit(AssistantReply {
                    kind: "reply",
                    text: reply.message,
                });
                return null;
            },
            let code: RunCode => {
                //# Pause before code that calls a tool needing approval
                let gated = needs_approval(code.code, tools, approvals);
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
                code_step(id, code, tools, emit)
            },
            let create: CreateTool => {
                let saved = tool_step(id, create, emit);
                tools = Toolbox.load();
                saved
            },
        };
        history.push(result);
    }
    emit(Failure {
        kind: "error",
        message: `gave up after ${MAX_STEPS} steps`,
    });
    null
}
