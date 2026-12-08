// One chat turn: load the conversation, append the user's message, run the agent, save.

function respond(chat_id: string, message: string, emit: (UiEvent) -> void) -> void {
    let chat = STORE.load_or_new(chat_id, message);
    // Save on every way out of this turn: reply, error, or panic.
    defer {
        STORE.save(chat);
    }
    chat.turns.push(UserTurn {
        kind: "user",
        text: message,
    });
    //# Label everything this turn records with the chat id
    let turn = trace.context(distinct_id = chat_id, metadata = { "message": message });
    run_agent(chat.turns, emit, $trace = turn.span(inputs = false));
}

function chat_view(id: string) -> ChatView? {
    if let chat: Conversation = STORE.load(id) {
        ChatView {
            id: chat.id,
            title: chat.title,
            events: replay(chat.turns),
        }
    } else {
        null
    }
}
