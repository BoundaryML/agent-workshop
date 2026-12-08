// create_baml_program: turn BAML source into a new program while this one is running.
// It is the one place this workshop calls reflect.Package.compile.

/// Compiles BAML source files into a new program, while this one is running.
/// The new program can call every function in this one as `host.*`, and the
/// agent's saved tools as `tools.*` when `tools` is given.
/// Code that doesn't compile throws reflect.errors.CompilationError;
/// render_diagnostics turns that into one `file:line: message` per problem.
function create_baml_program(
    files: map<string, string>,
    tools: reflect.Package? = null,
) -> reflect.Package {
    reflect.Package.compile(files, packages = sandbox_packages(tools))
}

// The packages a new program may use, by the name it imports them under.
function sandbox_packages(tools: reflect.Package?) -> map<string, reflect.Package> {
    let packages: map<string, reflect.Package> = { "host": reflect.Package.current() };
    if let saved: reflect.Package = tools {
        packages.set("tools", saved);
    }
    packages
}

// One `<file>:<line>: <message>` line per diagnostic.
function render_diagnostics(
    files: map<string, string>,
    error: reflect.errors.CompilationError,
) -> string {
    if (!error.diagnostics) {
        return error.message;
    }
    let first = files.keys().collect().at(0) ?? "run.baml";
    error.diagnostics
        .map((d) -> {
            let file = d.span?.file ?? first;
            let line = if let span: reflect.Span = d.span {
                (files.get(file) ?? "")
                    .slice(0, span.start)
                    .split("\n")
                    .length()
            } else {
                0
            };
            `${file}:${line}: ${d.message}`
        })
        .join("\n")
}

test "create_baml_program compiles code that can call the host" {
    let program = create_baml_program({ "hello.baml": `
        function hello() -> string {
            host.clip("hello world", 5)
        }
    ` });
    let hello = program.get_function<() -> string>("root.hello");
    assert.contains(hello(), "hello")
}

test "create_baml_program reports each problem with its file and line" {
    let files = { "bad.baml": "function f() -> int {\n  missing_name\n}" };
    let reason = {
        create_baml_program(files);
        "compiled"
    } catch (e) {
        let c: reflect.errors.CompilationError => render_diagnostics(files, c),
    };
    assert.equal(reason, "bad.baml:2: unresolved name: `missing_name`")
}
