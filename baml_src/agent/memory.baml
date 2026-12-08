// MEMORY.md: what the agent remembers about you, in every chat.
// The model rewrites the whole file with update_memory; every prompt starts with it.

const MEMORY_FILE = "MEMORY.md";

class UpdateMemory {
    kind: "update_memory",
    why: string @description("One short sentence: what changed"),
    memory: string
        @description(
            "The whole new MEMORY.md: a short Markdown bullet list. Keep what still holds, drop what the user takes back.",
        ),
}

function read_memory() -> string {
    if (!baml.fs.exists(MEMORY_FILE)) {
        return "";
    }
    baml.fs.read(MEMORY_FILE)
}

// update_memory: write the new file. The very next step's prompt already uses it.
function memory_step(id: string, update: UpdateMemory, emit: (UiEvent) -> void) -> ResultTurn {
    let before = read_memory();
    baml.fs.write(MEMORY_FILE, update.memory);
    emit(MemoryUpdated {
        kind: "memory",
        id: id,
        why: update.why,
        before: before,
        after: update.memory,
    });
    ResultTurn {
        kind: "result",
        ok: true,
        output: "saved MEMORY.md",
    }
}
