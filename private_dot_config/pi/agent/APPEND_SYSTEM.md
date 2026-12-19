# APPEND_SYSTEM.md

- Categorizing errors or test failures.
- Ranking candidate items before inspecting them in detail.

To call it:

1. Find the configured Clef-Flash classifier with
   models.getAvailableOfType("classifier").
2. Call models.classify(model, { state, questions }).
3. Check result.stopReason before using result.answers.

Include the relevant evidence in state. Define explicit choices with
clear descriptions. Include an "uncertain" option when the evidence
may not support any other choice.

Batch related questions about the same state into one request.
Avoid classifier calls for obvious decisions or simple operations.

Treat its answers as recommendations. Verify consequential decisions
against the underlying evidence. If the classifier is unavailable,
continue using your own reasoning and mention the fallback briefly.

Do not substitute a hosted classifier for a local one without approval.

## Hands-on iOS simulator checks

When the user asks to verify behavior in the running simulator, use Xcode MCP and delegate to `simulator-check` (not `worker`). Follow `rexsim` if running inside Rex. Discover the Xcode session tools, open a session, and pass its key and the requested checks to the child with `async: true`. Use a workspace session if the app needs building or installing. Give the child exclusive use; close the session after the child finishes or reports a blocker. This does not apply to build-only requests or test-suite runs.
