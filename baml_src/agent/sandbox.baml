// Runs model-written BAML: compile it at runtime against our own package, call `run()`.

const RUN_TIMEOUT_SECONDS = 30;

class CodeRejected {
    reason: string,

    implements baml.ToString {
        function to_string(self) -> string {
            self.reason
        }
    }
}

// One `run.baml:<line>: <message>` line per diagnostic.
function render_diagnostics(source: string, error: reflect.errors.CompilationError) -> string {
    if (!error.diagnostics) {
        return error.message;
    }
    error.diagnostics
        .map((d) -> {
            let line = if let span: reflect.Span = d.span {
                source.slice(0, span.start).split("\n").length()
            } else {
                0
            };
            `${d.span?.file ?? "run.baml"}:${line}: ${d.message}`
        })
        .join("\n")
}

// The packages model code may use, by the name it imports them under.
function sandbox_packages(tools: reflect.Package?) -> map<string, reflect.Package> {
    let packages: map<string, reflect.Package> = { "host": reflect.Package.current() };
    if let saved: reflect.Package = tools {
        packages.set("tools", saved);
    }
    packages
}

function compile_run(source: string, tools: reflect.Package?) -> reflect.AnyFunction {
    let pkg = reflect.Package.compile(
        { "run.baml": source },
        packages = sandbox_packages(tools),
    ) catch_all (e) {
        let c: reflect.errors.CompilationError => throw CodeRejected {
            reason: `compile error:\n${render_diagnostics(source, c)}`,
        },
        _ => throw CodeRejected {
            reason: `compile error: ${e}`,
        },
    };
    pkg.find_function<reflect.AnyFunction>("root.run")
        ?? throw CodeRejected {
            reason: "the code must define `function run() -> <any type>`",
        }
}

// Compiles and runs `source`, returning run()'s result as JSON. `tools` mounts as `tools.*`.
// The directive records every call as a span: its source, result, and error.
/// baml:$trace=trace.span
function run_code(source: string, tools: reflect.Package? = null) -> string {
    let run = compile_run(source, tools);
    //# Run on its own green thread, with a watchdog that cancels it
    let task = spawn { baml.json.stringify(reflect.call_any(run, {})) };
    let watchdog = spawn {
        baml.sys.sleep(baml.time.Duration.from_seconds(RUN_TIMEOUT_SECONDS));
        task.cancel();
    };
    defer {
        watchdog.cancel();
    }
    await task catch_all (e) {
        baml.panics.Cancelled => throw CodeRejected {
            reason: `timed out after ${RUN_TIMEOUT_SECONDS}s`,
        },
        let p: baml.panics.Panic => throw CodeRejected {
            reason: `panic: ${p}`,
        },
        _ => throw CodeRejected {
            reason: `runtime error: ${e}`,
        },
    }
}

test "run_code returns run()'s result as JSON" {
    assert.equal(run_code("function run() -> int[] { [1, 2, 3] }"), "[1,2,3]")
}

test "run_code can call the host package" {
    let out = run_code(`
        function run() -> string {
            host.clip("hello", 10)
        }
    `);
    assert.equal(out, `"hello"`)
}

test "run_code reports compile errors with line numbers" {
    let reason = run_code(
        "function run() -> int {\n  let a = 1;\n  missing_name + a\n}",
    ) catch (e) {
        CodeRejected => e.reason,
    };
    assert.equal(
        reason,
        "compile error:\nrun.baml:3: unresolved name: `missing_name`",
    )
}

test "run_code turns panics into errors" {
    let reason = run_code("function run() -> int { let xs: int[] = []; xs[3] }") catch (e) {
        CodeRejected => e.reason,
    };
    assert.contains(reason, "panic: IndexOutOfBounds")
}

test "run_code can call saved tools" {
    let tools = reflect.Package.compile({ "triple.baml": `
        /// Triples a number.
        function triple(n: int) -> int {
            n * 3
        }
    ` });
    assert.equal(
        run_code("function run() -> int { tools.triple(14) }", tools = tools),
        "42",
    )
}
