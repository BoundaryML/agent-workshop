// Secrets: API keys the agent's code can use but the model never sees. The values live in
// one file on the server. The prompt and the browser only ever get their names.

const SECRETS_FILE = ".data/secrets.json";

class Secrets {
    values: map<string, string>,

    function load() -> Secrets {
        if (!baml.fs.exists(SECRETS_FILE)) {
            return Secrets { values: {} };
        }
        baml.json.decode<Secrets>(baml.fs.read(SECRETS_FILE))
    }

    function names(self) -> string[] {
        self.values.keys().collect().sort_by_key((n) -> { n })
    }

    function set(self, name: string, value: string) -> Secrets {
        if (!valid_secret_name(name)) {
            throw BadSecretName { name: name };
        }
        let values = self.values;
        values.set(name, value);
        Secrets { values: values }.save()
    }

    function delete(self, name: string) -> Secrets {
        let values: map<string, string> = {};
        for (let n in self.names()) {
            if (n != name) {
                values.set(n, self.values.get(n) ?? "");
            }
        }
        Secrets { values: values }.save()
    }

    function save(self) -> Secrets {
        baml.fs.mkdir(".data", baml.fs.MkdirOptions { recursive: true });
        baml.fs.write_atomic(SECRETS_FILE, baml.json.stringify(self).to_utf8());
        // Only this user can read it.
        baml.fs.chmod(SECRETS_FILE, 0o600);
        self
    }

    // `text` with every stored value replaced by [secret:NAME], so a key that leaks into a
    // result, an error, or a trace never reaches the model.
    function redact(self, text: string) -> string {
        let out = text;
        for (let name in self.names()) {
            let value = self.values.get(name) ?? "";
            if (value.length() > 0) {
                out = out.replace_all(value, `[secret:${name}]`);
            }
        }
        out
    }
}

class BadSecretName {
    name: string,

    implements baml.ToString {
        function to_string(self) -> string {
            `bad secret name: ${self.name}. Use capitals, digits and _, like EXA_API_KEY`
        }
    }
}

class SecretMissing {
    name: string,

    implements baml.ToString {
        function to_string(self) -> string {
            `the secret ${self.name} is not set. Call host.secret("${self.name}") with the name written out, and the user is asked for it.`
        }
    }
}

function valid_secret_name(name: string) -> bool {
    baml.regex.new(`^[A-Z][A-Z0-9_]{0,63}$`).has_match(name)
}

/// Returns the API key or other secret the user saved under `name`, like "EXA_API_KEY".
/// Write the name out as a string. If the user hasn't saved it yet, the run pauses and
/// asks them. Never return or print the value: it shows up as [secret:NAME].
function secret(name: string) -> string {
    Secrets.load().values.get(name) ?? throw SecretMissing { name: name }
}

/// Asks the user to enter the secret `name` again, even if one is saved: call it when an
/// API rejects the key (401 or 403). Write the name out as a string. The run pauses for the
/// new value before any of the code runs, then this returns it, like secret().
function request_secret(name: string) -> string {
    secret(name)
}

// The secrets a program asks the user to enter again: `request_secret("NAME")` in its own
// source. Not in saved tools, or the tool would ask on every run.
function secrets_requested(source: string) -> string[] {
    let pattern = baml.regex.new(`\\brequest_secret\\s*\\(\\s*"([A-Za-z0-9_]+)"\\s*\\)`);
    let names: string[] = [];
    for (let m in pattern.match_all(source)) {
        let name = m.groups.at(1)?.text ?? "";
        if (name != "" && !names.includes(name)) {
            names.push(name);
        }
    }
    names
}

// The secrets `source` asks for, `secret("NAME")`, in the program and in the saved tools it calls.
function secrets_used(source: string, box: Toolbox) -> string[] {
    let pattern = baml.regex.new(`\\bsecret\\s*\\(\\s*"([A-Za-z0-9_]+)"\\s*\\)`);
    let bodies = [source].concat(
        tools_called(source, box).map((t) -> { box.sources.get(t) ?? "" }),
    );
    let names: string[] = [];
    for (let body in bodies) {
        for (let m in pattern.match_all(body)) {
            let name = m.groups.at(1)?.text ?? "";
            if (name != "" && !names.includes(name)) {
                names.push(name);
            }
        }
    }
    names
}

// The secrets `source` needs that the user hasn't saved. Empty means it can run now.
function missing_secrets(source: string, box: Toolbox, secrets: Secrets) -> string[] {
    secrets_used(source, box).filter((n) -> { !secrets.values.has(n) })
}

test "a program's secrets are found directly and through its tools" {
    let box = Toolbox.compile({ "exa_search": `
        /// Searches the web with Exa.
        function exa_search(query: string) -> string {
            host.secret("EXA_API_KEY") + query
        }
    ` });
    assert.equal(
        secrets_used(
            "function run() -> string { tools.exa_search(\"baml\") }",
            box,
        ),
        ["EXA_API_KEY"],
    );
    assert.equal(
        secrets_used(
            "function run() -> string { host.secret(\"GITHUB_TOKEN\") }",
            box,
        ),
        ["GITHUB_TOKEN"],
    );
    let secrets = Secrets {
        values: { "GITHUB_TOKEN": "ghp_123" },
    };
    assert.equal(
        missing_secrets(
            "function run() -> string { host.secret(\"GITHUB_TOKEN\") + tools.exa_search(\"a\") }",
            box,
            secrets,
        ),
        ["EXA_API_KEY"],
    )
}

test "request_secret asks again, and isn't mistaken for secret" {
    let box = Toolbox.compile({});
    let source = "function run() -> int { host.request_secret(\"EXA_API_KEY\").length() }";
    assert.equal(secrets_requested(source), ["EXA_API_KEY"]);
    assert.equal(secrets_used(source, box), [])
}

test "redact replaces every stored value with its name" {
    let secrets = Secrets {
        values: { "EXA_API_KEY": "sk-abc123" },
    };
    assert.equal(
        secrets.redact(`{"auth":"Bearer sk-abc123","again":"sk-abc123"}`),
        `{"auth":"Bearer [secret:EXA_API_KEY]","again":"[secret:EXA_API_KEY]"}`,
    )
}

test "secret names are capitals, digits and underscores" {
    assert.equal(valid_secret_name("EXA_API_KEY"), true);
    assert.equal(valid_secret_name("exa key"), false);
    assert.equal(valid_secret_name("../x"), false)
}
