// One chat turn: append the user's message and run the agent on the conversation.

// Conversations live in memory for now, keyed by chat id. Restarting forgets them.
const CHATS: map<string, Turn[]> = {};

function history_for(chat_id: string) -> Turn[] {
    if let existing: Turn[] = CHATS.get(chat_id) {
        return existing;
    }
    let fresh: Turn[] = [];
    CHATS.set(chat_id, fresh);
    fresh
}

function respond(chat_id: string, message: string, emit: (UiEvent) -> void) -> void {
    let history = history_for(chat_id);
    history.push(UserTurn {
        kind: "user",
        text: message,
    });
    //# Label everything this turn records with the chat id
    let turn = trace.context(distinct_id = chat_id, metadata = { "message": message });
    run_agent(history, emit, $trace = turn.span(inputs = false));
}
