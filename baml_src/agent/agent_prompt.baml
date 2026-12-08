// The agent's brain: given the conversation so far, pick the next action.

// The actions the model can choose. The union IS the menu of tools.
class HttpRequest {
    kind: "http_request",
    method: "GET" | "POST" | "PUT" | "PATCH" | "DELETE",
    url: string,
    headers: map<string, string>,
    body: string @description("Empty for GET"),
}

class Reply {
    kind: "reply",
    message: string @description("Markdown reply to the user. Ends the turn."),
}

type Action = HttpRequest | Reply;

// Claude Code's structured output needs an object at the root, so the union rides in a field.
class Step {
    action: Action,
}

function NextStep(history: Turn[]) -> Step {
    client: Model
    prompt: `
        ${role("system")}
        You are a friendly assistant. Each step, choose ONE action. Use http_request to get
        facts from public JSON APIs instead of answering from memory; you will see each
        result and can take more steps. When you have what you need, choose reply. Reply in
        GitHub-flavored Markdown and link sources by title.
        ${for (let t in history)}
        ${role(turn_role(t))}
        ${turn_text(t)}
        ${endfor}
        ${ctx.output_format()}
    `
}
