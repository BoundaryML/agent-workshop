// Saved conversations: one JSON file per chat in .data/chats/, so they survive restarts.

const CHATS_DIR = ".data/chats";
const TITLE_CHARS = 60;

class Conversation {
    id: string,
    title: string,
    updated_at: string,
    turns: Turn[],
    // The step waiting for the user's approval, if any.
    pending: PendingApproval?,
}

class ChatSummary {
    id: string,
    title: string,
    updated_at: string,
}

class BadChatId {
    id: string,

    implements baml.ToString {
        function to_string(self) -> string {
            `bad chat id: ${self.id}`
        }
    }
}

class ChatStore {
    dir: string,

    function path(self, id: string) -> string {
        // Ids come from the browser: letters, digits, dashes, so they can't escape the folder.
        if (!baml.regex.new(`^[A-Za-z0-9-]{1,64}$`).has_match(id)) {
            throw BadChatId { id: id };
        }
        `${self.dir}/${id}.json`
    }

    function load(self, id: string) -> Conversation? {
        let path = self.path(id);
        if (!baml.fs.exists(path)) {
            return null;
        }
        baml.json.decode<Conversation>(baml.fs.read(path))
    }

    // The saved conversation, or a new empty one titled after its first message.
    function load_or_new(self, id: string, first_message: string) -> Conversation {
        self.load(id)
            ?? Conversation {
                id: id,
                title: first_message.chars().slice(0, TITLE_CHARS).join(""),
                updated_at: baml.time.Instant.now().to_string(),
                turns: [],
                pending: null,
            }
    }

    function save(self, chat: Conversation) -> void {
        chat.updated_at = baml.time.Instant.now().to_string();
        baml.fs.mkdir(self.dir, baml.fs.MkdirOptions { recursive: true });
        baml.fs.write_atomic(
            self.path(chat.id),
            baml.json.stringify(chat, indent = 2).to_utf8(),
        );
    }

    // Newest first.
    function list(self) -> ChatSummary[] {
        if (!baml.fs.exists(self.dir)) {
            return [];
        }
        baml.fs
            .read_dir(self.dir)
            .filter((e) -> { e.is_file && e.name.ends_with(".json") })
            .filter_map((e) -> { self.load(e.name.replace(".json", "")) })
            .map((c) -> {
                ChatSummary {
                    id: c.id,
                    title: c.title,
                    updated_at: c.updated_at,
                }
            })
            .sort_by_key((c) -> { c.updated_at })
            .reverse()
    }
}

const STORE = ChatStore { dir: CHATS_DIR };

class ChatView {
    id: string,
    title: string,
    events: UiEvent[],
}

// Rebuilds the UI events of a saved chat, so reopening it looks like it did live.
function replay(turns: Turn[]) -> UiEvent[] {
    let events: UiEvent[] = [];
    let pending = "";
    let n = 0;
    for (let turn in turns) {
        n += 1;
        let id = `saved-${n}`;
        match (turn) {
            let u: UserTurn => {
                events.push(UserMessage {
                    kind: "user",
                    text: u.text,
                });
            },
            let a: ActionTurn => {
                pending = id;
                match (a.action) {
                    let r: Reply => {
                        events.push(AssistantReply {
                            kind: "reply",
                            text: r.message,
                        });
                    },
                    let c: RunCode => {
                        events.push(CodeStarted {
                            kind: "code",
                            id: id,
                            why: c.why,
                            code: c.code,
                        });
                    },
                    let m: UpdateMemory => {
                        events.push(ToolCall {
                            kind: "tool_call",
                            id: id,
                            name: "update_memory",
                            args: { "why": m.why },
                        });
                    },
                    let t: CreateTool => {
                        events.push(ToolCall {
                            kind: "tool_call",
                            id: id,
                            name: "create_tool",
                            args: { "name": t.name },
                        });
                    },
                }
            },
            let r: ResultTurn => {
                events.push(ToolResult {
                    kind: "tool_result",
                    id: pending,
                    ok: r.ok,
                    output: r.output,
                });
            },
        }
    }
    events
}

test "a conversation survives a JSON round trip" {
    let chat = Conversation {
        id: "abc",
        title: "hi",
        updated_at: "now",
        turns: [
            UserTurn {
                kind: "user",
                text: "hi",
            },
            ActionTurn {
                kind: "action",
                action: RunCode {
                    kind: "run_code",
                    why: "check",
                    code: "function run() -> int { 1 }",
                },
            },
            ResultTurn {
                kind: "result",
                ok: true,
                output: "1",
            },
            ActionTurn {
                kind: "action",
                action: Reply {
                    kind: "reply",
                    message: "one",
                },
            },
        ],
        pending: null,
    };
    let back = baml.json.decode<Conversation>(baml.json.stringify(chat));
    assert.equal(back, chat);
    assert.equal(replay(back.turns).length(), 4)
}

test "chat ids cannot escape the chats folder" {
    let message = STORE.path("../../etc/passwd") catch (e) {
        BadChatId => e.to_string(),
    };
    assert.equal(message, "bad chat id: ../../etc/passwd")
}
