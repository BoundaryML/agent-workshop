// The one built-in tool: a plain HTTP request. The agent builds everything else on top of it.

// Longer bodies are cut so one response can't flood the model's context.
const MAX_BODY_CHARS = 20000;

class HttpResult {
    status: int,
    body: string,
}

// Cuts `text` to `max` characters and says how much was dropped.
function clip(text: string, max: int) -> string {
    if (text.length() <= max) {
        return text;
    }
    `${text.slice(0, max)}\n[truncated: showing ${max} of ${text.length()} characters]`
}

/// Sends an HTTP request and returns the status code and body, truncated to 20000 characters.
/// In code that decodes JSON, use baml.http.fetch or baml.http.send instead: they never truncate.
function http_request(
    url: string,
    method: "GET" | "POST" | "PUT" | "PATCH" | "DELETE" = "GET",
    headers: map<string, string> = {},
    body: string = "",
) -> HttpResult {
    let req = baml.http.Request.from_url(url)
        .set_method(method)
        .set_headers(headers)
        .set_body(body);
    let resp = baml.http.send(req, timeout = baml.time.Duration.from_seconds(20));
    HttpResult {
        status: resp.status_code,
        body: clip(resp.text(), MAX_BODY_CHARS),
    }
}

test "clip keeps short text and marks long text" {
    assert.equal(clip("abc", 5), "abc");
    assert.equal(
        clip("abcdef", 3),
        "abc\n[truncated: showing 3 of 6 characters]",
    )
}
