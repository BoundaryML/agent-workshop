// Preview a Boundary Cloud dashboard before you upload it: GET /dashboard serves
// dashboards/agent.html, and answers its boundary.query(sql) calls with `baml query`, so it
// shows the same data it will show in the cloud. Needs `baml cloud auth login`.

const DASHBOARD_HTML = "dashboards/agent.html";

// Boundary Cloud defines `boundary` before the page's script runs. This stands in for it.
const DASHBOARD_SHIM = `
    <script>
    window.boundary = {
      async query(sql) {
        const r = await fetch("/dashboard/query", { method: "POST", body: sql });
        if (!r.ok) throw new Error(await r.text());
        const j = await r.json();
        return { rows: j.rows.map((row) => Object.fromEntries(j.columns.map((c, i) => [c.name, row[i]]))) };
      },
      openSpan(id) { console.log("openSpan", id); },
    };
    </script>
`;

function serve_dashboard() -> baml.http.Response {
    let html = baml.fs.read(DASHBOARD_HTML);
    baml.http.Response.new(
        200,
        { "content-type": "text/html; charset=utf-8" },
        html
            .replace("<style>", `${DASHBOARD_SHIM}\n<style>`)
            .to_utf8(),
    )
}

// Runs one read-only SELECT with the CLI, against the project in baml.toml.
function dashboard_query(sql: string) -> baml.http.Response {
    let out = baml.sys.run(
        "baml",
        args = [
            "--agent-skill-check",
            "off",
            "query",
            "--output-format",
            "json",
            sql,
        ],
        timeout = baml.time.Duration.from_seconds(60),
        capture_output = true,
    );
    if (out.exit_code != 0) {
        return text_response(502, out.stderr.to_string());
    }
    baml.http.Response.new(200, { "content-type": "application/json" }, out.stdout)
}
