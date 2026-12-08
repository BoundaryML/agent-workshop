// The chat AI function: the conversation goes in, the assistant's reply comes out.

class Message {
    role: "user" | "assistant",
    content: string,
}

class Reply {
    message: string @description("Markdown reply to the user"),
}

function Chat(history: Message[]) -> Reply {
    client: Model
    prompt: `
        ${role("system")}
        You are a friendly assistant. Reply in GitHub-flavored Markdown.
        Keep answers short unless asked for detail.
        ${for (let m in history)}
        ${role(m.role)}
        ${m.content}
        ${endfor}
        ${ctx.output_format()}
    `
}
