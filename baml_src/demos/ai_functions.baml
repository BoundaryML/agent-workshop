// Workshop demo: AI functions with structured output. Try:
//   baml run -e 'Summarize("BAML is a language for building AI agents. It has types and an HTTP server.")'
//   baml run -e 'ExtractPokemon("I caught a level 12 pikachu and a shiny level 30 gyarados")'
//   baml run -e 'ExtractPokemon@spec("a level 5 eevee").prompt()'

class Summary {
    one_line: string,
    keywords: string[],
}

function Summarize(text: string) -> Summary {
    client: Model
    prompt: `
        Summarize this text.
        ${ctx.output_format()}

        ${text}
    `
}

class CaughtPokemon {
    species: string @description("lowercase species name"),
    level: int,
    shiny: bool,
}

class Party {
    pokemon: CaughtPokemon[],
}

// The return type IS the schema: the model must produce a Party.
function ExtractPokemon(text: string) -> Party {
    client: Model
    prompt: `
        Extract every pokemon mentioned.
        ${ctx.output_format()}

        ${text}
    `
}

test "ExtractPokemon parses a saved reply, no model call" {
    let party = ExtractPokemon@spec("a level 5 eevee").parse(
        `{"pokemon": [{"species": "eevee", "level": 5, "shiny": false}]}`,
    );
    assert.equal(party.pokemon, [
        CaughtPokemon {
            species: "eevee",
            level: 5,
            shiny: false,
        },
    ])
}
