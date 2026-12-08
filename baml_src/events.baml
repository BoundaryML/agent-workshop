// What the server streams to the UI. Each event is one JSON object with a `kind`.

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

type UiEvent = Status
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
