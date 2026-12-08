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
    | ToolSaved
    | ApprovalRequested
    | SecretRequested
    | MemoryUpdated;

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

// The agent wants to run code that calls a tool needing approval. The turn ends here;
// the user's next request answers it.
class ApprovalRequested {
    kind: "approval",
    id: string,
    why: string,
    code: string,
    tools: string[],
}

// The agent wants to run code that needs a secret the user hasn't entered. Like an
// approval, the turn ends here. Only the names go to the browser, never a value.
class SecretRequested {
    kind: "secret",
    id: string,
    why: string,
    code: string,
    names: string[],
    // The ones already saved: the user is replacing them.
    replacing: string[],
}

function secret_request(
    id: string,
    code: RunCode,
    names: string[],
    saved: Secrets,
) -> SecretRequested {
    SecretRequested {
        kind: "secret",
        id: id,
        why: code.why,
        code: code.code,
        names: names,
        replacing: names.filter((n) -> { saved.values.has(n) }),
    }
}

// update_memory rewrote MEMORY.md.
class MemoryUpdated {
    kind: "memory",
    id: string,
    why: string,
    before: string,
    after: string,
}
