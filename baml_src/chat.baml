// One chat turn: remember the message, run the agent, remember the reply.

// Conversations live in memory for now, keyed by chat id. Restarting forgets them.
const CHATS: map<string, Message[]> = {};

function history_for(chat_id: string) -> Message[] {
    if let existing: Message[] = CHATS.get(chat_id) {
        return existing;
    }
    let fresh: Message[] = [];
    CHATS.set(chat_id, fresh);
    fresh
}

// Agent events, translated for the UI. Others (model calls, messages) are skipped.
function to_ui_event(e: ai.events.Event) -> UiEvent? {
    match (e) {
        let t: ai.events.ToolRequested => ToolCall {
            kind: "tool_call",
            id: t.id,
            name: t.name,
            args: baml.json.from(t.args),
        },
        let t: ai.events.ToolCompleted => ToolResult {
            kind: "tool_result",
            id: t.id,
            ok: true,
            output: t.text(),
        },
        let t: ai.events.ToolFailed => ToolResult {
            kind: "tool_result",
            id: t.id,
            ok: false,
            output: t.message,
        },
        _ => null,
    }
}

function respond(chat_id: string, message: string, emit: (UiEvent) -> void) -> void {
    let history = history_for(chat_id);
    history.push(Message {
        role: "user",
        content: message,
    });
    emit(Status {
        kind: "status",
        text: "thinking",
    });
    //# Run the agent loop, streaming each tool call to the UI
    let agent = ai.Agent.new(client = Model, max_steps = 12, on_event = (e) -> {
        if let ev: UiEvent = to_ui_event(e) {
            emit(ev);
        }
    });
    let reply = agent.run(Chat@spec(history)).value.message;
    history.push(Message {
        role: "assistant",
        content: reply,
    });
    emit(AssistantReply {
        kind: "reply",
        text: reply,
    });
}
