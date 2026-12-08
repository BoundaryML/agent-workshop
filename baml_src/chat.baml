// One chat turn. For now the "agent" just echoes; the next steps give it a brain.

function respond(chat_id: string, message: string, emit: (UiEvent) -> void) -> void {
    emit(Status {
        kind: "status",
        text: "thinking",
    });
    emit(AssistantReply {
        kind: "reply",
        text: `You said: **${message}**`,
    });
}
