// Tests for the fake mail API. Each writes to its own scratch outbox, never .data/outbox.jsonl.

function remove_if_exists(path: string) -> void {
    if (baml.fs.exists(path)) {
        baml.fs.remove(path);
    }
}

function mail_request(headers: map<string, string>, body: string) -> baml.http.ServerRequest {
    baml.http.ServerRequest {
        method: "POST",
        url: "/mail/send",
        headers: headers,
        body: body,
    }
}

const EMAIL_JSON = `{"to": "team@example.com", "subject": "Hi", "body": "Top story"}`;

test "mail sends when the User-Agent switch is off" {
    let server = MailServer {
        require_user_agent: false,
        outbox: ".data/test_outbox_send_off.jsonl",
    };
    defer {
        remove_if_exists(".data/test_outbox_send_off.jsonl");
    }
    let resp = server.send(mail_request({}, EMAIL_JSON));
    assert.equal(resp.status_code, 200);
    assert.contains(
        baml.fs.read(".data/test_outbox_send_off.jsonl"),
        "team@example.com",
    )
}

test "mail rejects a request without a User-Agent once required" {
    let server = MailServer {
        require_user_agent: true,
        outbox: ".data/test_outbox_reject.jsonl",
    };
    let resp = server.send(mail_request({}, EMAIL_JSON));
    assert.equal(resp.status_code, 400);
    let err = baml.json.decode<MailError>(resp.text());
    assert.equal(err.error, "user_agent_required");
    assert.contains(err.message, "User-Agent")
}

test "mail accepts a User-Agent header in any case" {
    let server = MailServer {
        require_user_agent: true,
        outbox: ".data/test_outbox_any_case.jsonl",
    };
    defer {
        remove_if_exists(".data/test_outbox_any_case.jsonl");
    }
    let resp = server.send(
        mail_request({ "User-Agent": "workshop-agent/1.0" }, EMAIL_JSON),
    );
    assert.equal(resp.status_code, 200)
}

test "mail explains a malformed body" {
    let server = MailServer {
        require_user_agent: false,
        outbox: ".data/test_outbox_malformed.jsonl",
    };
    let resp = server.send(mail_request({}, `{"to": "a@example.com"}`));
    assert.equal(resp.status_code, 400);
    assert.equal(
        baml.json.decode<MailError>(resp.text()).error,
        "invalid_body",
    )
}

test "the settings route flips the switch" {
    let server = MailServer {
        require_user_agent: false,
        outbox: ".data/test_outbox_settings.jsonl",
    };
    server.update(baml.http.ServerRequest {
        method: "PUT",
        url: "/mail/settings",
        headers: {},
        body: `{"require_user_agent": true}`,
    });
    assert.equal(server.require_user_agent, true)
}
