// The model behind every AI function. Clients are ordinary values that implement `ai.Client`.

// Runs through your local `claude` CLI login: no API key needed.
const Model = claude_code.ClaudeCodeClient.new(model = "sonnet");

// Have an API key instead? Swap `Model` for one of these:
//   const Model = anthropic.Client.new(model = "claude-sonnet-5-5"); // reads ANTHROPIC_API_KEY
//   const Model = openai.ResponsesClient.new(model = "gpt-6-luna"); // reads OPENAI_API_KEY
