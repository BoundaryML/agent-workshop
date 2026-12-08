// An agent is just a while loop: ask the model for an action, run it, feed the result back.

const MAX_STEPS = 10;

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

// Runs the request; the model sees the status line, then the body.
function execute(req: HttpRequest) -> string {
    let r = http_request(
        req.url,
        method = req.method,
        headers = req.headers,
        body = req.body,
    );
    `HTTP ${r.status}\n${r.body}`
}

function tool_call_event(id: string, req: HttpRequest) -> ToolCall {
    ToolCall {
        kind: "tool_call",
        id: id,
        name: "http_request",
        args: baml.json.from({ "method": req.method, "url": req.url }),
    }
}

// Runs the loop until the model replies. Every action and result is appended to `history`.
function run_agent(history: Turn[], emit: (UiEvent) -> void) -> void {
    let step = 0;
    while (step < MAX_STEPS) {
        step += 1;
        //# Ask the model for the next action
        emit(Status {
            kind: "status",
            text: `thinking (step ${step})`,
        });
        let action = NextStep(history).action;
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
        if let req: HttpRequest = action {
            emit(tool_call_event(id, req));
            let (let ok, let output) = (true, execute(req)) catch_all (e) {
                _ => (false, e.to_string()),
            };
            history.push(ResultTurn {
                kind: "result",
                ok: ok,
                output: output,
            });
            emit(ToolResult {
                kind: "tool_result",
                id: id,
                ok: ok,
                output: output,
            });
        }
    }
    emit(Failure {
        kind: "error",
        message: `gave up after ${MAX_STEPS} steps`,
    });
}

test "tool_call_event shows the method and url" {
    let ev = tool_call_event("s1", HttpRequest {
        kind: "http_request",
        method: "GET",
        url: "https://pokeapi.co/api/v2/pokemon/eevee",
        headers: {},
        body: "",
    });
    assert.equal(ev.name, "http_request");
    assert.equal(
        baml.json.stringify(ev.args),
        `{"method":"GET","url":"https://pokeapi.co/api/v2/pokemon/eevee"}`,
    )
}
