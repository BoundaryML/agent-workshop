// The agent's brain: given the conversation so far, pick the next action.

class Reply {
    kind: "reply",
    message: string @description("Markdown reply to the user. Ends the turn."),
}

// One action now covers every tool: the model writes a program that calls them.
class RunCode {
    kind: "run_code",
    why: string @description("One short sentence: what this code finds out"),
    code: string @description("A complete BAML source file defining `function run() -> T`"),
}

// Saves a reusable tool for every future chat: the agent improves itself.
class CreateTool {
    kind: "create_tool",
    name: string @description("snake_case; the function's name and the file's name"),
    code: string
        @description(
            "A complete BAML source file: a /// doc comment, then `function <name>(...) -> T`",
        ),
}

type Action = RunCode | CreateTool | UpdateMemory | Reply;

// Claude Code's structured output needs an object at the root, so the union rides in a field.
class Step {
    action: Action,
}

function baml_cheatsheet() -> string {
    `
        BAML in brief (TypeScript-shaped, snake_case, strict):
          let x = 1; x = x + 1;                    // let is reassignable; no const/var in bodies
          let names: string[] = []; names.push(n); // arrays: push/map/filter/find/length()/join/at(i)/slice
          for (let p in party) { ... }             // iterates values; while (cond) { ... }
          if (a > b) { "big" } else { "small" }    // if/else is an expression; NO ternary
          xs.map((p) -> { p.name })                // closures always have parens, ->, and braces
          xs.sort_by_key((s) -> { 0 - s.points })  // sort descending by negating the key
          \`Hi \${p.name}, you have \${n} points\`    // backtick strings interpolate; "a" + 1 does NOT compile
          let m: map<string, int> = {}; m.set(k, v); m.get(k) ?? 0
          let futures = urls.map((u) -> { spawn { baml.http.fetch(u).text() } });
          let bodies: string[] = await baml.future.all(futures); // parallel; annotate the type
          int / int truncates: 7 / 2 == 3; use 7 / 2.0 for floats
          xs.at(0) returns T? (null if missing); xs[0] panics when empty; use ?? for defaults
          Keyword args use =, never :   host.http_request(url, method = "POST")
          class Row { name: string, total: int, }  // you may declare your own classes
          Construct: Row { name: "a", total: 1 }   // fields use :, args use =
          Host types need the host. prefix: host.HttpResult (never bare HttpResult)
          HTTP + JSON: declare a class with just the fields you need (T? if it may be missing):
            let resp = baml.http.fetch(url); // resp.status_code, resp.ok(), resp.text()
            let text = resp.text();
            let data = baml.json.decode<GeoResponse>(text); // extra JSON keys are ignored
            A JSON key that is a keyword (type, class): name the field type_ref @alias("type") and
            decode with baml.json.decode<T>(text, naming = baml.json.Naming.Aliased)
          POST: baml.http.send(baml.http.Request.from_url(url).set_method("POST")
                  .set_headers({"content-type": "application/json"}).set_body(baml.json.stringify(body)))
          No x! operator: unwrap optionals with ?? default, or if let v: T = opt { ... }
          The last expression of a block is its value; use return x; only to exit early.
    `
}

function NextStep(history: Turn[], api: string, memory: string) -> Step {
    client: Model
    prompt: `
        ${role("system")}
        You are a friendly assistant. You get things done by writing small BAML
        programs. Each step, choose ONE action:

        run_code: write a BAML source file that defines
            function run() -> SomeType { ... }
          It is compiled and run immediately, and you get its return value as JSON (or the
          compile or runtime error, which you should fix and retry). Return only what you
          need, keep results small, and call independent tools in parallel with spawn.
        create_tool: save a reusable BAML function as a tool. Do this when the user asks
          for a new tool or capability, or when you wrote logic worth reusing. The code is one
          file: a /// doc comment (the tool's description), then
            function <name>(params) -> SomeType { ... }
          plus any classes or helpers it needs. Inside a tool, call built-ins as host.<fn>
          and other saved tools by their bare name. Saved tools persist across chats and
          restarts. After saving, call it from run_code as tools.<name>(...) to try it.
          If a saved tool fails because an API changed, read the error, save a fixed version
          with create_tool under the same name, then retry what the user asked.
        update_memory: rewrite MEMORY.md, your notes about the user that every chat starts
          with. Use it when the user tells you how to talk to them, a preference, or a fact
          to keep ("remember...", "from now on..."), or asks you to forget something. Write
          the whole file as short bullets: keep what still holds, drop what they take back.
        reply: answer the user in GitHub-flavored Markdown. Link sources by title.

        MEMORY.md, what you remember about this user. Follow it in every reply:

        ${if (memory.trim() == "") { "(empty)" } else { memory }}

        Some saved tools need the user's approval: a program that calls one waits until the
        user approves it. If they deny it, don't try again another way; tell them what you
        would have done and ask how to go on.

        API keys and other secrets: call host.secret("EXA_API_KEY") with the name written
        out as a string, in run_code or inside a saved tool. If the user hasn't entered it,
        the run pauses and the UI asks them for it. You never see the value: it shows up as
        [secret:EXA_API_KEY]. Never ask the user to paste a key into the chat. If an API
        rejects a key (401 or 403), run code that starts with host.request_secret("NAME")
        and then retries: the user is asked for a new value before your code runs.

        Email: there is no real mail service. To send an email, POST JSON
        {"to", "subject", "body"} to http://127.0.0.1:4321/mail/send, the workshop's fake
        mail API. It needs no key, pretends to send, and replies {"status": "sent", "to"}.
        Never use a third-party email service such as Resend or SendGrid.

        Use code for facts instead of answering from memory. Your code can call:

        ${api}

        ${baml_cheatsheet()}
        ${for (let t in history)}
        ${role(turn_role(t))}
        ${turn_text(t)}
        ${endfor}
        ${ctx.output_format()}
    `
}
