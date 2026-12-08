// One chat turn: load the conversation, append the user's message, run the agent, save.

function respond(
    chat_id: string,
    user: string,
    message: string,
    approval: "approve" | "deny" | null,
    emit: (UiEvent) -> void,
) -> void {
    let chat = STORE.load_or_new(chat_id, message);
    // Save on every way out of this turn: reply, error, or panic.
    defer {
        STORE.save(chat);
    }
    //# A step paused for approval: this request's answer becomes its result
    if let pending: PendingApproval = chat.pending {
        chat.pending = null;
        match (resolve_approval(pending, approval == "approve", emit)) {
            let again: PendingApproval => {
                chat.pending = again;
                return;
            },
            let result: ResultTurn => chat.turns.push(result),
        }
    }
    if (message != "") {
        chat.turns.push(UserTurn {
            kind: "user",
            text: message,
        });
    }
    //# Label everything this turn records: who sent it (distinct_id) and tags (metadata)
    let turn = trace.context(distinct_id = user, metadata = {
        "chat": chat_id,
        "turn": chat.turns.filter((t) -> { t is UserTurn }).length(),
        "message": message,
    });
    chat.pending = run_agent(chat.turns, emit, $trace = turn.span(inputs = false));
}

function chat_view(id: string) -> ChatView? {
    if let chat: Conversation = STORE.load(id) {
        let events = replay(chat.turns);
        // A paused step shows as its approval request, not as code that never finished.
        if let pending: PendingApproval = chat.pending {
            events = events.slice(0, events.length() - 1);
            let secrets = pending.secrets ?? [];
            if (secrets.length() > 0) {
                events.push(
                    secret_request(pending.id, pending.code, secrets, Secrets.load()),
                );
            } else {
                events.push(ApprovalRequested {
                    kind: "approval",
                    id: pending.id,
                    why: pending.code.why,
                    code: pending.code.code,
                    tools: pending.tools,
                });
            }
        }
        ChatView {
            id: chat.id,
            title: chat.title,
            events: events,
        }
    } else {
        null
    }
}
