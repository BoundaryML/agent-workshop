// Runs model-written BAML: turn it into a program with create_baml_program, call its `run()`.

const RUN_TIMEOUT_SECONDS = 30;

class CodeRejected {
    reason: string,

    implements baml.ToString {
        function to_string(self) -> string {
            self.reason
        }
    }
}

// Compiles and runs `source`, returning run()'s result as JSON. `tools` mounts as `tools.*`.
// The directive records every call as a span: its source, result, and error.
/// baml:$trace=trace.span
function run_code(source: string, tools: reflect.Package? = null) -> string {
    let files = { "run.baml": source };
    let program = create_baml_program(files, tools = tools) catch (e) {
        let c: reflect.errors.CompilationError => throw CodeRejected {
            reason: `compile error:\n${render_diagnostics(files, c)}`,
        },
    };
    let run = program.find_function<reflect.AnyFunction>("root.run")
        ?? throw CodeRejected {
            reason: "the code must define `function run() -> <any type>`",
        };
    //# Run on its own green thread, with a watchdog that cancels it
    let task = spawn { baml.json.stringify(reflect.call_any(run, {})) };
    //# Secret values never leave this function: results and errors are redacted
    let secrets = Secrets.load();
    let watchdog = spawn {
        baml.sys.sleep(baml.time.Duration.from_seconds(RUN_TIMEOUT_SECONDS));
        task.cancel();
    };
    defer {
        watchdog.cancel();
    }
    let out = await task catch_all (e) {
        baml.panics.Cancelled => throw CodeRejected {
            reason: `timed out after ${RUN_TIMEOUT_SECONDS}s`,
        },
        let p: baml.panics.Panic => throw CodeRejected {
            reason: secrets.redact(`panic: ${p}`),
        },
        _ => throw CodeRejected {
            reason: secrets.redact(`runtime error: ${e}`),
        },
    };
    secrets.redact(out)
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
    let tools = create_baml_program({ "triple.baml": `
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
