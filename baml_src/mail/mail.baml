// A fake email API served by this same program. Flipping `require_user_agent` mid-workshop
// changes its contract, so the agent's saved send_email tool breaks and has to repair itself.

const MAIL = MailServer {
    require_user_agent: false,
    outbox: ".data/outbox.jsonl",
};

class Email {
    to: string,
    subject: string,
    body: string,
}

class MailSettings {
    require_user_agent: bool,
}

class MailError {
    error: "user_agent_required" | "invalid_body" | "invalid_settings",
    message: string,
}

class MailSent {
    status: "sent",
    to: string,
}

class MailServer {
    require_user_agent: bool,
    // One JSON email per line.
    outbox: string,

    // POST /mail/send
    function send(self, req: baml.http.ServerRequest) -> baml.http.Response {
        if (self.require_user_agent && !has_header(req, "user-agent")) {
            return json_status(400, MailError {
                error: "user_agent_required",
                message: "This API now requires a User-Agent header that names your client, for example \"User-Agent: workshop-agent/1.0\".",
            });
        }
        let email = baml.json.decode<Email>(req.body) catch_all (e) {
            _ => {
                return json_status(400, MailError {
                    error: "invalid_body",
                    message: `Send JSON with string fields "to", "subject" and "body". ${e}`,
                });
            },
        };
        let dir = self.outbox.split("/").slice(0, -1).join("/");
        if (dir) {
            baml.fs.mkdir(dir, baml.fs.MkdirOptions { recursive: true });
        }
        let previous = if (baml.fs.exists(self.outbox)) {
            baml.fs.read(self.outbox)
        } else {
            ""
        };
        baml.fs.write(self.outbox, `${previous}${baml.json.stringify(email)}\n`);
        json_status(200, MailSent {
            status: "sent",
            to: email.to,
        })
    }

    // GET /mail/settings
    function settings(self) -> MailSettings {
        MailSettings {
            require_user_agent: self.require_user_agent,
        }
    }

    // PUT /mail/settings
    function update(self, req: baml.http.ServerRequest) -> baml.http.Response {
        let next = baml.json.decode<MailSettings>(req.body) catch_all (e) {
            _ => {
                return json_status(400, MailError {
                    error: "invalid_settings",
                    message: `Send {"require_user_agent": true} or false. ${e}`,
                });
            },
        };
        self.require_user_agent = next.require_user_agent;
        json_status(200, self.settings())
    }
}

// Header names are case-insensitive.
function has_header(req: baml.http.ServerRequest, name: string) -> bool {
    req.headers.keys().collect().some((k) -> {
        k.to_lower_case() == name
    })
}
