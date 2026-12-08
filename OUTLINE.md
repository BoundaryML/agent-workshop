# Workshop outline

## Setup

### Install BAML

1. If you’re on a mac, this is really easy assuming you already have brew, just do `brew install baml` . If not, just tell your agent to install from `boundaryml.com/quickstart` and it should be able to figure it out
2. Clone the template
3. Run `baml agent install` in the repo. It installs the BAML skill for Claude Code and Codex, so your coding agent writes BAML that matches the toolchain you have.

### Make sure a harness CLI is installed (your choice)

1. Claude code

(or have an anthropic/openai API key)

* also works with regular anthropic calls

### Boundary Cloud

1. Boundary Cloud is our cloud platform, we’ll need this to get the most out of a self-improving agent written in BAML, it has a very generous free tier and you don’t need a credit card.
2. Run `baml cloud auth login` in your terminal and it should take you to the page to login or create an account
3. From there, tell your agent to create a new baml project, alongside a new boundary cloud project where your data will live
4. Run `baml cloud projects list` and check that the project name matches `[boundary] project` in `baml.toml` (it may have a suffix, like `agent-workshop-1`)

## Dynamic compilation

1. **What is it?** When your code at runtime literallyt akes a string and compiles/runs it and produces a result.
2. **What are the ways of doing dynamic compilation?**
   1. Claude Code — the harness asks the model to rwite a bash script like ‘grep’ and runs it.
   2. Javascript eval
      1. problems with it
      2. security issues
   3. Node VM isolates
      1. also security issues?
   4. Python monty
   5. Psychoscript
   6. BAML also has its own ‘compile(..) and run(..)’
      1. will talk more about reflection in a sec
3. **Where does this compilation happen?** There’s many ways for security reasons:
   1. Within the same python process in the machine you have
   2. A separate process, in the same server
   3. A separate container
4. **Security**
   1. OpenAI hugging face incident
   2. why it’s not sound
   3. even Cloud Providers have issues with security
      1. spectre attacks for example
      2. if a model is misaligned it could generate code at runtime that tries to escape its sandbox.
   4. reading cpu temperatures

## Lets make a little agent that uses codemode to call some APIs first.

*<architecture, very simple first>*

1. **Lets setup the UI first**
2. **First lets make a little agent**
   1. An agent is just a while loop
   2. that executes tools, pumps them back into the context.
3. **Background info**
   1. How to make Claude code call a baml tool
   2. BAML AI functions
      1. BAML comes with built-in AI capabilities.
      2. BAML used to be DSL for AI.
      3. Describe what an AI Function is
         1. How does it work under the hood? What are all the steps an AI function does?
            1. What are clients?
               1. They just implement ai.Provider
      4. Call an AI function a few times
      5. switch to Claude code provider, do the same thing, get it to return structured data.
4. **AI function tools**
   1. call it several times. When there’s tools baml runs it as agent-mode.
5. **Lets create two tools**
   * Hackernews API
   * https://pokeapi.co/
6. **Now lets make the LLM choose between tools** (output type is union)
   1. *<architecture>*
7. **How do we make this dynamic?**
   1. return a string (code)
   2. then we need to create sort of an environment in which we can add this code to.
      1. Lets run compile(..) and make sure the code has access to all the functions we have written here.
   3. **What if the code never finishes? Timeouts.**
      1. The model can write `while (true) { ... }` or call an API that hangs
      2. Run the code with `spawn`, plus a watchdog that sleeps 30 seconds and then calls `task.cancel()`
      3. The code stops at its next checkpoint (an `await` or any I/O), and the model gets "timed out after 30s" as the result
      4. Or wrap it in `baml.future.with_timeout(limit, () -> { ... })`, which throws `baml.errors.Timeout`
      5. Gotcha: a loop that only computes (no await, no I/O) has no checkpoint, so it is never interrupted
8. **Lets run it again.**
9. **We should figure out how to observe this better**
10. **BAML Query**
    1. Every run records spans. Query them with SQL: `baml query "SELECT span_name, status, duration FROM spans ..."`
    2. Run it again, see it pop up.
    3. *<can also leave it and come back later>*
11. **Problem:**
    1. **Dynamic tools:** What if I want to tell my agent to make a new tool?
       1. The agent needs to write the code
       2. We need to store the code somewhere
       3. Then much later:
          1. we can inject all this code into the ‘environment’ the LLM will execute code in.
          2. LLM: “lets find all the tools that we have registered”
          3. We need a way to list all the functions that are available in this environment
          4. Use reflection.
             1. Hows this related to eval
             2. What is reflection? What’s the idea? access all parts of the code when it is running.
                1. like holding up a mirror
             3. Other usescases:
                1. Databases can store schemas of tools etc (reflect.AnyFunction)
             4. Show a very simple code example
             5. What are all the APIs for reflection?
                1. maybe a little playground where we click code around and it gives us what reflect api is that idk.
    2. **Lets build dynamic tool capability:**
       1. *<architecture, or flow diagram>*
    3. CRUD API for tool-additions
    4. A place to store and load them
    5. How to inject into reflect.package.compile(…)
12. **Chat with our agent, rehash what we have done**
    1. *<come up with prompts to do>*
    2. Send an email (fake tool)
    3. add exa api (get exa api key)
    4. (another free api?) (npm, [crates.io](http://crates.io), etc?)
13. **Too many tools for the prompt: let the agent look them up (search and describe)**
    1. **The problem**
       1. Every saved tool goes into every prompt, docs and classes included. Fine for 3 tools, too much for 300: slow, expensive, and the model gets confused.
       2. And some things the agent can call aren't tools at all. Ask "send email to vbv@... that there's food in the fridge" without saying how: the agent doesn't know our server has a mail API, so it invents an email service (Resend, SendGrid) and asks you for a key.
       3. We could add a line about the mail API to the prompt... and another for the next API, and so on.
    2. **Instead, two built-in tools (same as the codemode demo):**
       1. `host.search("email")`: the best matches, each with its path and a one-line description
       2. `host.describe("mail")`: the full declaration of a tool or API, by path ("tools.send_email", "mail.send") or for everything under "host", "tools" or "mail"
    3. **One catalog behind both**
       1. Built-in tools and saved tools come from reflection (reflect.signature, the same as 11)
       2. HTTP APIs our server hosts (the fake mail API) have no BAML signature, so we write their declaration down once
       3. Scoring: a word scores 3 if it names the path ("email" contains mail), 1 if it's only in the description
    4. **The agent can also ask about BAML itself:** `host.describe("baml.fs")` runs `baml describe` and returns the real docs for the installed toolchain, so it doesn't guess
    5. **The prompt doesn't change**
       1. A tool's `///` docs are prompt text: "search before you write a tool or call an outside service" lives in search's docs, not the system prompt
       2. Saved tools are now listed one line each (signature + summary). Their docs and classes wait for describe.
    6. **Run it again:** same email request. It calls describe("mail"), reads the declaration, POSTs to /mail/send, and says nothing was really delivered.
    7. **Try it:** "What does baml.fs let you do?" Then add /mail/settings to the catalog and ask how to make the mail API require a User-Agent.
14. **Internal Dashboard** — lets build a dashboard for our agent, using the queries from 10
    1. What's on it
       1. tiles: turns, code runs, saved tools, errors
       2. the actions the model chose, chats, tools it saved, code it ran
       3. profiles
       4. the actual conversations that were had for each run: open a chat, then a turn, and see every step
       5. its own trace view: each step as a row (model, code, tool, `GET`), and click one to see the prompt reason, the program, the result, or the HTTP request and response
    2. Hide the plumbing
       1. Every `spawn` is a span too, and a cancelled one (our timeout watchdog) shows as an error
       2. Show only our own functions (`user.*`) and HTTP requests, and label each row by what it is
    3. Rules for a Boundary dashboard
       1. One HTML file, no network: no web fonts, no CDN scripts
       2. Data comes from `boundary.query(sql)`
       3. Move between pages with `location.hash`, and keep every view custom instead of linking into Boundary's viewer
       4. Preview it locally at `/dashboard` before you upload it with `baml cloud dashboards update`
    4. builds it
15. **Ok, so now we need to save these conversations, and load them again.**
    1. How to preserve state
       1. Lets store it in a file
       2. *<prompt it>*
16. **Run it again, close the app, reopen it.** It should work now.
17. **Have the app show us the state of what the agent is doing, and surface more events (the thinking, etc) when we chat with it.**
    1. The loop already sends typed events over SSE (status, code, result, reply), and the UI draws each kind. Adding a state is one new event type.
    2. write our own custom event handlers/ ai.Agent loop.
       1. two options: use the @spec thing and run the agent like that
       2. or write our own ai.Agent loop as well or something? like an ai-sdk like interface?
18. **Ok, now we made an agent that improves itself by adding more tools to its disposal**
    1. Lets now have it FIX a tool that breaks
19. **We will deploy a change to our fake email server to require a User-Agent header**
    1. Flip a switch on the server (sidebar toggle, or `PUT /mail/settings {"require_user_agent": true}`)
    2. It will expect this in the headers.
    3. The server returns a good error that says what to fix: `400 {"error": "user_agent_required", "message": "This API now requires a User-Agent header that names your client, for example \"User-Agent: workshop-agent/1.0\"."}`
20. **Now lets run the agent again and ask it to send an email.**
    1. It fails: the saved send_email tool throws, and the error comes back as the step's result, in the history like any other result
    2. No new tool or loop code needed: the model reads the error and calls create_tool with the same name, which overwrites agent_tools/send_email.baml with the header added
       1. If the fix doesn't compile, saving it fails with line-numbered errors, and it tries again
       2. One line in the prompt tells it to: "If a saved tool fails because an API changed, read the error, save a fixed version under the same name, then retry"
    3. Then it retries the email, and it works
    4. Every later chat gets the fixed tool, because the fix lives in agent_tools/, not in one conversation
    5. *<show the diff between the old and new tool>*
21. **Ok sending emails like this is too dangerous, can we actually add approvals?**
    1. what would we like to happen?
    2. whats the process like?
    3. ‘when a tool is chosen, we check the approvals metadata for it (iirc)’, then we block the request on the loop, serialize the state i think, and wait for the next user request.
       1. *<show me a proper diagram, animation>*
22. **Now lets add a way to input an API key safely. So the agent will never look at it.** (same pause as approvals, so this one is quick)
    1. we need a new tool.
       1. `host.secret("EXA_API_KEY")`: the agent's code asks for a key by name, never by value
    2. *<diagram> / sequence diagram or something with the UI.*
    3. **Where do the values live?**
       1. In a file on the server (.data/secrets.json), never in the prompt, never sent to the browser
       2. The UI only ever sees the names
    4. **What if the key isn't set yet?**
       1. Before running, we check which secrets the code (and the tools it calls) needs, like approvals
       2. If one is missing, the loop pauses, the same way approvals pause it
       3. The UI shows a password box: "This code needs EXA_API_KEY". Save and continue, and the code runs.
    5. **Keep it out of everything the model sees**
       1. Every result and error is scanned, and any secret value is replaced with [secret:EXA_API_KEY]
       2. The same goes for traces in Boundary Cloud
    6. **What if the key is wrong?**
       1. Exa says 401. The key is saved, so nothing asks again.
       2. In the UI: every key in the Secrets tab has a Replace button
       3. The agent can ask too: `host.request_secret("EXA_API_KEY")` pauses for a new value even when one is saved, then retries
    7. **Is this actually safe?**
       1. The model never sees the key, but its code runs in our process, so it could still read the file. Same "pretend sandbox" as section 4 (Security).
    8. **Try it:** "add a tool to search the Exa API", paste the key when it asks, then ask it something.
23. **Adding memory**
    1. Sometimes you want the agent to remember thngs like ‘please talk to me concisely’ or ‘can you speak in a very bubbly tone’ or ‘talk to me like gen alpha texts’
    2. Lets build a [MEMORY.md](http://MEMORY.md) file the agent can update as we talk to it.
24. **Track users: who is using the agent, and how far do they get?**
    1. **Problem:** the dashboard counts chats and turns, but not people. 40 turns could be one person stuck, or 40 people who asked once.
    2. The browser keeps a user id in localStorage (`?user=ana` in the URL plays another user) and sends it with each message
    3. **The trace context API** (mini guide)
       1. `trace.context(distinct_id = user, metadata = {...})`: distinct_id is who, metadata is tags
       2. It reaches every span under the call: functions, spawned tasks, HTTP requests, even from the model's code
       3. Patches nest: inner tags add to outer ones, `null` removes one. `trace.current_context()` reads it.
    4. distinct_id was the chat in step 6. Now it's the user, and the chat becomes a tag (`chat`, `turn`, `message`)
    5. **Query it:** `GROUP BY context_distinct_id`, read tags with `context_metadata['chat']`
    6. **Dashboard:** a funnel (asked, agent ran code, sent an email, started a 2nd chat), a users table, a page per user with tokens
    7. Privacy: an opaque id, not an email; no secrets in tags
25. **Lets do a `baml codequality` pass.**
    1. first commit
    2. then have claude run that, and improve the quality.
    3. We can check the diff when we are back.
26. **Now lets add the ability to paste images**
