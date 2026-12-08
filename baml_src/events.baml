// What the server streams to the UI. Each event is one JSON object with a `kind`.

// Only in replays of saved chats; live, the browser draws the user's own message.
class UserMessage {
    kind: "user",
    text: string,
}

class Status {
    kind: "status",
    text: string,
}

class AssistantReply {
    kind: "reply",
    text: string,
}

class Failure {
    kind: "error",
    message: string,
}

type UiEvent = UserMessage
    | Status
    | AssistantReply
    | Failure
    | ToolCall
    | ToolResult
    | CodeStarted
    | CodeFinished
    | ToolSaved;

class ToolCall {
    kind: "tool_call",
    id: string,
    name: string,
    args: json,
}

class ToolResult {
    kind: "tool_result",
    id: string,
    ok: bool,
    output: string,
}

class CodeStarted {
    kind: "code",
    id: string,
    why: string,
    code: string,
}

class CodeFinished {
    kind: "code_result",
    id: string,
    ok: bool,
    output: string,
}

class ToolSaved {
    kind: "tool_saved",
    name: string,
    signature: string,
    description: string,
    code: string,
}
