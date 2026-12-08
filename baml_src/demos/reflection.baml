// Workshop demo: reflection, the program looking at itself. Try:
//   baml run -e 'describe_function(http_request)'
//   baml run -e 'list_package_functions()'
//   baml run -e 'call_by_name("clip", { "text": "hello world", "max": 5 })'
//   baml run -e 'reflect.Type.of<HttpResult>().to_baml()'

// A function value describes its own name, parameters, return type, and `///` docs.
function describe_function(f: reflect.AnyFunction) -> string {
    let sig = reflect.signature(f);
    `${signature_line(sig)}\n  ${sig.docstring ?? "(no docs)"}`
}

// Every function in this program, by name, with its type.
function list_package_functions() -> string[] {
    reflect.Package.current()
        .functions()
        .entries()
        .collect()
        .map((pair) -> { `${pair.0}: ${pair.1}` })
}

// Look a function up by name at run time and call it with named arguments.
function call_by_name(name: string, args: map<string, unknown>) -> string {
    let f = reflect.Package.current().get_function<reflect.AnyFunction>(`root.${name}`);
    baml.json.stringify(reflect.call_any(f, args))
}

// Compile brand-new source at run time and pull a typed function out of it.
function compile_and_call() -> int {
    let pkg = reflect.Package.compile({ "double.baml": `
        function double(n: int) -> int {
            n * 2
        }
    ` });
    let double = pkg.get_function<(int) -> int>("root.double");
    double(21)
}

test "reflection sees the http_request tool" {
    assert.contains(describe_function(http_request), "-> HttpResult");
    assert.equal(
        call_by_name("clip", { "text": "hello", "max": 9 }),
        `"hello"`,
    );
    assert.equal(compile_and_call(), 42)
}
