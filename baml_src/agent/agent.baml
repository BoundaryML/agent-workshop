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

// Runs the loop until the model replies. Every action and result is appended to `history`.
function run_agent(history: Turn[], emit: (UiEvent) -> void) -> void {
    let api = host_api();
    let step = 0;
    while (step < MAX_STEPS) {
        step += 1;
        //# Ask the model for the next action
        emit(Status {
            kind: "status",
            text: `thinking (step ${step})`,
        });
        let action = NextStep(history, api).action;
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
            let (let ok, let output) = (true, run_code(code.code)) catch_all (e) {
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
    }
    emit(Failure {
        kind: "error",
        message: `gave up after ${MAX_STEPS} steps`,
    });
}
