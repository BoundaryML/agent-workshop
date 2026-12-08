// HTTP server: the chat API (server-sent events), the single-page UI in web/, and the fake mail API.

const DEFAULT_ADDR = "127.0.0.1:4321";
const INDEX_HTML = "web/index.html";

class ChatRequest {
    chat_id: string,
    // Who is chatting: the browser keeps an id in localStorage. Older pages send none.
    user: string?,
    message: string,
    // The answer to a step waiting for approval. Any new message without one denies it.
    approval: "approve" | "deny" | null,
}

class ApprovalSetting {
    required: bool,
}

class SecretValue {
    value: string,
}

function text_response(status: int, body: string) -> baml.http.Response {
    baml.http.Response.new(
        status,
        { "content-type": "text/plain; charset=utf-8" },
        body.to_utf8(),
    )
}

function json_response(value: unknown) -> baml.http.Response {
    json_status(200, value)
}

function json_status(status: int, value: unknown) -> baml.http.Response {
    baml.http.Response.new(
        status,
        { "content-type": "application/json" },
        baml.json.stringify(value).to_utf8(),
    )
}

function serve_index() -> baml.http.Response {
    // Read on every request so edits to the page show up on refresh.
    let html = baml.fs.read(INDEX_HTML) catch_all (e) {
        _ => {
            return text_response(500, `could not read ${INDEX_HTML}: ${e}`);
        },
    };
    baml.http.Response.new(
        200,
        { "content-type": "text/html; charset=utf-8" },
        html.to_utf8(),
    )
}

function sse_frame(ev: UiEvent) -> uint8array {
    `data: ${baml.json.stringify(ev)}\n\n`.to_utf8()
}

function serve_chat(req: baml.http.ServerRequest) -> baml.http.Response {
    let body = baml.json.decode<ChatRequest>(req.body) catch_all (e) {
        _ => {
            return text_response(400, `invalid chat request: ${e}`);
        },
    };
    let resp = baml.http.Response.new_streaming(200, {
        "content-type": "text/event-stream",
        "cache-control": "no-cache",
    });
    // Writes must happen after the handler returns the response.
    spawn {
        let emit = (ev: UiEvent) -> void {
            resp.write(sse_frame(ev)) catch_all (_) {
                _ => null,
            };
        };
        respond(
            body.chat_id,
            body.user ?? "anonymous",
            body.message,
            body.approval,
            emit,
        ) catch_all (e) {
            _ => emit(Failure {
                kind: "error",
                message: e.to_string(),
            }),
        };
        resp.end() catch_all (_) {
            _ => null,
        };
    };
    resp
}

function route(req: baml.http.ServerRequest) -> baml.http.Response {
    let path = req.url.split("?").at(0) ?? "/";
    match (req.method) {
        "GET" if path == "/" => serve_index(),
        "POST" if path == "/api/chat" => serve_chat(req),
        "GET" if path == "/dashboard" => serve_dashboard(),
        "POST" if path == "/dashboard/query" => dashboard_query(req.body),
        "GET" if path == "/api/tools" => json_response(list_tools()),
        "GET" if path == "/api/chats" => json_response(STORE.list()),
        "GET" if path == "/api/memory" => text_response(200, read_memory()),
        "GET" if path.starts_with("/api/chats/") => {
            if let view: ChatView = chat_view(path.replace("/api/chats/", "")) {
                json_response(view)
            } else {
                text_response(404, "no such chat")
            }
        },
        "PUT" if path.starts_with("/api/tools/") && path.ends_with("/approval") => {
            let name = path.replace("/api/tools/", "").replace("/approval", "");
            let setting = baml.json.decode<ApprovalSetting>(req.body);
            Approvals.load().set(name, setting.required);
            json_response(list_tools())
        },
        "DELETE" if path.starts_with("/api/tools/") => {
            Toolbox.load().delete(path.replace("/api/tools/", ""));
            json_response(list_tools())
        },
        // Secrets: the browser can set and delete them, but only ever reads their names.
        "GET" if path == "/api/secrets" => json_response(Secrets.load().names()),
        "PUT" if path.starts_with("/api/secrets/") => {
            let value = baml.json.decode<SecretValue>(req.body).value;
            let name = path.replace("/api/secrets/", "");
            json_response(Secrets.load().set(name, value).names())
        },
        "DELETE" if path.starts_with("/api/secrets/") => {
            json_response(
                Secrets.load()
                    .delete(path.replace("/api/secrets/", ""))
                    .names(),
            )
        },
        "POST" if path == "/mail/send" => MAIL.send(req),
        "GET" if path == "/mail/settings" => json_response(MAIL.settings()),
        "PUT" if path == "/mail/settings" => MAIL.update(req),
        _ => text_response(404, `no route for ${req.method} ${path}`),
    }
}

function main() -> void {
    let addr = (baml.env.get("ADDR") catch_all (_) {
        _ => null,
    }) ?? DEFAULT_ADDR;
    let server = baml.http.Server.bind(addr);
    log.info(`Listening on http://${server.addr()}`);
    server.serve((req) -> {
        route(req) catch_all (e) {
            _ => text_response(500, e.to_string()),
        }
    });
}
