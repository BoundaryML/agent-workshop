// The chat AI function: the conversation goes in, the assistant's reply comes out.

class Message {
    role: "user" | "assistant",
    content: string,
}

class Reply {
    message: string @description("Markdown reply to the user"),
}

// With `tools:`, calling Chat runs an agent loop: the model may call tools
// any number of times before it returns the Reply.
function Chat(history: Message[]) -> Reply {
    client: Model
    tools: [http_request]
    prompt: `
        ${role("system")}
        You are a friendly assistant. Get facts from public JSON APIs with http_request
        instead of answering from memory.
        Reply in GitHub-flavored Markdown. Link sources by title.
        Keep answers short unless asked for detail.
        ${for (let m in history)}
        ${role(m.role)}
        ${m.content}
        ${endfor}
        ${ctx.output_format()}
    `
}
