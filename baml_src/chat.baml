// One chat turn: remember the message, ask the model, remember the reply.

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

function respond(chat_id: string, message: string, emit: (UiEvent) -> void) -> void {
    let history = history_for(chat_id);
    history.push(Message {
        role: "user",
        content: message,
    });
    //# Ask the model
    emit(Status {
        kind: "status",
        text: "thinking",
    });
    let reply = Chat(history).message;
    history.push(Message {
        role: "assistant",
        content: reply,
    });
    emit(AssistantReply {
        kind: "reply",
        text: reply,
    });
}
