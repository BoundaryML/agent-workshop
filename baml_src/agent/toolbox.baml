// Tools the agent writes for itself. A tool is one BAML file in agent_tools/, named after
// its function. All of them compile into one `tools` package, mounted next to `host`.

const TOOLS_DIR = "agent_tools";

class InvalidTool {
    reason: string,

    implements baml.ToString {
        function to_string(self) -> string {
            self.reason
        }
    }
}

class Toolbox {
    // Tool name -> BAML source.
    sources: map<string, string>,
    package: reflect.Package,

    // Reads every saved tool from disk and compiles them together.
    function load() -> Toolbox {
        let sources: map<string, string> = {};
        let exists = baml.fs.exists(TOOLS_DIR);
        if (exists) {
            for (let entry in baml.fs.read_dir(TOOLS_DIR)) {
                if (entry.is_file && entry.name.ends_with(".baml")) {
                    sources.set(
                        entry.name.replace(".baml", ""),
                        baml.fs.read(`${TOOLS_DIR}/${entry.name}`),
                    );
                }
            }
        }
        Toolbox.compile(sources)
    }

    function compile(sources: map<string, string>) -> Toolbox {
        let files: map<string, string> = {};
        for (let (let name, let source) in sources.entries()) {
            files.set(`${name}.baml`, source);
        }
        let package =
            reflect.Package.compile(files, packages = { "host": reflect.Package.current() });
        Toolbox {
            sources: sources,
            package: package,
        }
    }

    // Each tool's entry point: the function named after its file.
    function functions(self) -> reflect.AnyFunction[] {
        self.sources.keys().collect().filter_map((name) -> {
            self.package.find_function<reflect.AnyFunction>(`root.${name}`)
        })
    }

    // Checks a new tool against the saved ones, then writes it to disk.
    function save(self, name: string, code: string) -> Toolbox {
        // A tool name like "get_weather": lowercase letters, digits, underscores.
        if (!baml.regex.new(`^[a-z][a-z0-9_]*$`).has_match(name)) {
            throw InvalidTool {
                reason: `tool names are snake_case identifiers, got "${name}"`,
            };
        }
        let candidate = Toolbox.compile({ ...self.sources, name: code }) catch_all (e) {
            let c: reflect.errors.CompilationError => throw InvalidTool {
                reason: `compile error:\n${render_diagnostics(code, c)}`,
            },
            _ => throw InvalidTool {
                reason: `compile error: ${e}`,
            },
        };
        let entry = candidate.package.find_function<reflect.AnyFunction>(`root.${name}`)
            ?? throw InvalidTool {
                reason: `the code must define a function named ${name}`,
            };
        if (!reflect.signature(entry).docstring) {
            throw InvalidTool {
                reason: `add a /// doc comment above function ${name}: it is the tool's description`,
            };
        }
        baml.fs.mkdir(TOOLS_DIR, baml.fs.MkdirOptions { recursive: true });
        baml.fs.write(`${TOOLS_DIR}/${name}.baml`, code);
        candidate
    }

    function delete(self, name: string) -> void {
        let path = `${TOOLS_DIR}/${name}.baml`;
        if (baml.fs.exists(path)) {
            baml.fs.remove(path);
        }
    }
}

// The agent's create_tool action. Traced so the dashboard can list saved tools.
/// baml:$trace=trace.span
function save_tool(name: string, code: string) -> ToolInfo {
    let saved = Toolbox.load().save(name, code);
    let entry = saved.package.find_function<reflect.AnyFunction>(`root.${name}`)
        ?? throw InvalidTool {
            reason: `missing function ${name}`,
        };
    tool_info(entry, "agent")
}

test "a toolbox compiles tools that call the host and each other" {
    let box = Toolbox.compile({
        "preview": `
            /// The first n characters of some text.
            function preview(text: string, n: int) -> string {
                host.clip(text, n)
            }
        `,
        "headline": `
            /// A one-word preview.
            function headline(text: string) -> string {
                preview(text.split(" ")[0], 100)
            }
        `,
    });
    let names = box.functions().map((f) -> {
        reflect.signature(f).name ?? ""
    });
    assert.equal(names.sort_by_key((n) -> { n }), ["headline", "preview"]);
    let headline = box.package.get_function<(string) -> string>("root.headline");
    assert.equal(headline("BAML compiles code at run time"), "BAML")
}

test "saving rejects a tool without a docstring" {
    let box = Toolbox.compile({});
    let reason = {
        box.save("bare", "function bare() -> int { 1 }");
        "saved"
    } catch (e) {
        InvalidTool => e.reason,
    };
    assert.contains(reason, "doc comment")
}

test "saving rejects code that does not compile" {
    let box = Toolbox.compile({});
    let reason = {
        box.save("broken", "/// Broken.\nfunction broken() -> int { \"x\" }");
        "saved"
    } catch (e) {
        InvalidTool => e.reason,
    };
    assert.contains(reason, "compile error")
}
