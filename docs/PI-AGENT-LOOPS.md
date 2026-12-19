# Pi implement → verify → repair loops

Research note — 2026-11-11. This note is research and design guidance only; it does not implement a loop.

## Executive conclusion

A bounded, project-local opt-in loop is compatible with Pi, but it should be a **verification-gated continuation**, not an unconditional “keep trying” loop. The strongest fit in the sources is Anthropic’s evaluator–optimizer pattern: run an implementation, evaluate it against explicit criteria, and ask for another repair only when the evaluator supplies actionable failure evidence. The exact proposal of **three** repair attempts is not supported by these sources as a correctness guarantee. Treat three as a configurable cost/safety budget (and expose the reason the loop stopped), not as evidence that the task is complete.

A minimum design should:

1. Require explicit project-local opt-in and a configured verification command.
2. Verify only at Pi’s `agent_before_settle` boundary, not `agent_end` or `agent_settled`.
3. Continue only after a failed verification, with bounded diagnostic output and `continue: true` once for that boundary invocation.
4. Enforce independent limits: repair-attempt count, verifier wall-clock timeout, and a session/run budget. Stop on repeated/no-progress failures.
5. Record a baseline result before edits where practical; never call `git commit` or `git push` itself.
6. Report “verification command passed” separately from “task is correct”; green tests are evidence, not a proof of requirements or absence of regressions.

## Sources read

The primary sources below were fetched and read. URLs are included so that mutable web sources can be rechecked.

1. **Anthropic, “Building effective agents”** (published 2024-12-19):
   <https://www.anthropic.com/research/building-effective-agents>
   
   Read the definitions of workflows versus agents, the evaluator–optimizer workflow, agent stopping conditions, coding-agent feedback, and the warning that automated testing does not replace human review.

2. **Anthropic’s official Claude Code plugins repository, Ralph Loop plugin** at commit `30202c767cfaf325212b3921ab484f83adaec850`:
   - Plugin overview: <https://github.com/anthropics/claude-plugins-official/blob/30202c767cfaf325212b3921ab484f83adaec850/plugins/ralph-loop/README.md>
   - Stop hook: <https://github.com/anthropics/claude-plugins-official/blob/30202c767cfaf325212b3921ab484f83adaec850/plugins/ralph-loop/hooks/stop-hook.sh>
   - Hook registration: <https://github.com/anthropics/claude-plugins-official/blob/30202c767cfaf325212b3921ab484f83adaec850/plugins/ralph-loop/hooks/hooks.json>
   - Setup script: <https://github.com/anthropics/claude-plugins-official/blob/30202c767cfaf325212b3921ab484f83adaec850/plugins/ralph-loop/scripts/setup-ralph-loop.sh>
   
   Read the state-file setup, max-iteration handling, completion promise, session isolation, transcript extraction, corruption handling, and stop-hook response.

3. **Claude Code official hooks documentation** (current, unversioned):
   <https://docs.claude.com/en/docs/claude-code/hooks>
   
   Read the `Stop` input and decision-control sections, including `stop_hook_active`, the continuation cap, cancellation caveat, `last_assistant_message`, and the distinction between ordinary stops and `StopFailure`.

4. **Installed Pi coding-agent package, version 1.5.2** (Node 24.11.1 install):
   - Package root: `/Users/derrik.fleming/.local/share/mise/installs/node/24.11.1/lib/node_modules/@earendil-works/pi-coding-agent`
   - Extension lifecycle/API: `docs/extensions.md` (especially the `agent_start / agent_end / agent_before_settle / agent_settled` and `turn_start / turn_end` sections)
   - Event wire semantics: `docs/json.md`
   - SDK run/abort semantics: `docs/sdk.md`
   - Retry defaults: `docs/settings.md`
   - Compiled implementation: `dist/core/agent-session.js`
   - Exported types: `dist/core/extensions/types.d.ts`

   The installed package declares repository `https://github.com/earendil-works/pi.git`, directory `packages/coding-agent`, and engine `node >=22.19.0`. No Pi TypeScript source checkout was present in this installed package; the implementation evidence available locally is the compiled `dist` and its shipped docs/types.

## Findings: facts versus recommendations

### Anthropic’s architecture guidance

**Facts from the Anthropic article:**

- A **workflow** uses predefined code paths to orchestrate LLMs and tools; an **agent** lets the LLM dynamically direct its process and tool use.
- Anthropic recommends starting with the simplest solution and adding complexity only when it demonstrably improves outcomes. Workflows favor predictability for well-defined tasks; agents favor flexibility where the number and nature of steps cannot be hardcoded.
- The evaluator–optimizer workflow is a loop in which one LLM generates a response and another evaluates it and provides feedback. Anthropic identifies two fit signals: improvement should be demonstrable when feedback is articulated, and the LLM should be able to provide useful feedback.
- Agents should obtain “ground truth” from the environment, such as tool results or code execution, and commonly have explicit stopping conditions such as a maximum number of iterations.
- Coding is a good agent domain because solutions can be checked with automated tests and agents can iterate using test results as feedback. The article explicitly says automated testing verifies functionality, while human review remains important for broader system requirements.
- Anthropic describes agent autonomy as bringing higher cost and compounding-error risk, and recommends extensive sandboxed testing and guardrails.

**Recommendation for Pi:** A local implement/verify/repair feature is closer to a **fixed workflow wrapped around an agent** than to an unconstrained autonomous agent. The verifier is the evaluator; its output must be concrete enough to guide repair. Keep the loop opt-in because it trades latency and cost for potentially better outcomes.

### Claude Code’s official Ralph plugin

**Facts from the plugin at the cited commit:**

- Ralph is implemented as a `Stop` hook. When the session tries to stop, the hook can return `{ "decision": "block", "reason": ... }`; the reason is fed back as the next instruction.
- The setup script creates project-local `.claude/ralph-loop.local.md` state with `iteration`, `max_iterations`, `completion_promise`, and (when available) a session ID. The stop hook checks the session ID so another Claude session in the same project does not consume the loop state.
- The loop feeds the **same prompt** back each time; modified files and git history provide persistence. It is not a separate evaluator model and does not itself establish that tests or requirements are satisfied.
- The plugin defaults to unlimited iterations (`--max-iterations 0`) unless the operator supplies a limit. Its README recommends always setting a reasonable maximum as an escape hatch.
- A completion promise is exact text inside `<promise>...</promise>` and is accepted only when the hook sees the exact configured phrase. This is a model-asserted completion signal, not independent proof.
- The stop hook validates numeric state, handles missing/corrupt state and transcript files by stopping, caps transcript parsing to the last 100 assistant lines, and atomically replaces the state file when incrementing the iteration.
- The implementation does not automatically commit or push. It does read transcript data and write its loop state file.

**Facts from the official Claude Code hooks documentation:**

- `Stop` does not run for a user interrupt; API errors use `StopFailure`, whose output is ignored for continuation. A loop must not assume every failed response reaches the ordinary stop hook.
- Stop input includes `stop_hook_active`, `last_assistant_message`, `background_tasks`, and `session_crons`. The docs specifically say to use `stop_hook_active` or transcript state to avoid a condition that never resolves.
- Claude Code applies an eight-consecutive-continuation cap after stop hooks continue a turn eight times in a row; the count resets when Claude calls a tool. The cap can be configured with `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`. This is a product-specific guard, not a universal loop design rule.
- A hook can provide ordinary feedback through `hookSpecificOutput.additionalContext`, or block with `decision: "block"` and a required reason. The docs call out that the continuation safety protections apply to both.

**Recommendation for Pi:** Ralph is useful evidence that a stop-boundary hook can make a self-referential coding loop practical, but it is a poor template to copy literally. A Pi loop should use an independent verifier result rather than a completion phrase, should default to finite behavior, and should stop on cancellation, no progress, verifier timeout, or budget exhaustion. Pi’s session-boundary API is different from Claude Code’s Stop-hook JSON API.

### Pi 1.5.2 lifecycle and continuation semantics

**Facts from the installed Pi docs/types/source:**

- `agent_end` ends one low-level run, but Pi may still retry, compact and retry, or process queued work. `agent_settled` means Pi will not continue automatically and is notification-only.
- `agent_before_settle` is the final actionable boundary. A handler can return `entries` and `continue: true`. Pi commits valid boundary drafts and then makes one next provider request when continuation is needed.
- The docs warn that an unconditional `continue: true` is evaluated again after the next response and can create an endless loop. Existing tool results, steering, or follow-up work can satisfy the next request, so a handler must not count “requested continuation” as necessarily equal to “one new model call.”
- If a run is aborted while `agent_before_settle` handlers are running, valid returned entries are still committed but requested continuation is suppressed. `agent_settled` handlers run after the session is idle; actions requested there are deferred until settled handlers finish.
- `turn_end` is another actionable boundary. It runs after assistant and tool-result messages are persisted, can append context edits/custom messages, and can request one next provider request. For this use case, however, verifying only after the agent’s natural work is complete is less surprising than running a verifier after every turn.
- Pi’s compiled run loop (`dist/core/agent-session.js`, `_startRun`) repeatedly handles natural retries/compaction/queues, then calls `_runBeforeSettleBoundary()`. That method commits returned drafts, checks abort state, checks whether the proposed context can continue, and returns whether to call `agent.continue()`.
- Pi’s extension context exposes `abort()`, `isIdle()`, `hasPendingMessages()`, `getContextUsage()`, and an optional `signal`. The exported types describe `signal` as undefined when the agent is not streaming. The `agent_before_settle` event type itself has no documented abort signal.
- `session.abort()` sets an abort flag, aborts Pi’s agent/retry/compaction work, and, when a pre-settlement handler is active, suppresses continuation after that handler returns. The compiled source does not automatically terminate an arbitrary child process launched by an extension handler.
- In this installed version the default Pi agent-level transient retry setting is enabled with `retry.maxRetries: 3`. That retry count concerns recognized transient failures, not code-repair attempts, and must not be presented as justification for a three-repair policy.
- Print mode returns nonzero for an `error` or `aborted` assistant response, but JSON mode exposes failed/aborted events without necessarily making the process nonzero. RPC clients should consume events through `agent_settled` when completion matters.
- Project-local `.pi/extensions` resources load only after project trust is resolved. Extensions run with the Pi process’s operating-system permissions, so an opt-in verifier command is executable code and must be treated as trusted.

**Recommendation for Pi:** Use `agent_before_settle` for a final verification gate. On a failure, append a compact, non-display or displayable custom message containing the command, exit status, timeout/cancellation state, and bounded diagnostics, then return `continue: true`. On success, return no continuation. Guard the handler with explicit per-run state so a successful verifier or an already-exhausted budget cannot be re-entered into an endless continuation.

## Proposed minimum design (not implemented)

### Configuration and scope

- Put the extension in `.pi/extensions/` and require a project-local opt-in configuration file (for example, an enabled flag plus one verifier command). Do not enable it globally by default.
- Make the verifier command explicit rather than guessing package-manager commands. Configuration should identify the working directory, timeout, maximum repair attempts, and output limits.
- The loop extension itself must never invoke `git commit`, `git push`, or any publication operation. It should not alter the user’s branch except through the agent’s ordinary repair work. Treat verifier commands as arbitrary project code and document that they may themselves mutate files unless the project chooses a read-only command.

### State machine

1. **Start:** Record a run identifier and the initial git/worktree observation (at minimum status and a diff hash) before the first repair cycle. Run the configured verifier once if a baseline is needed. A failing baseline is a known condition, not automatically a regression introduced by the agent.
2. **Natural agent work:** Let Pi’s normal agent loop operate. Do not treat `agent_end` as final completion.
3. **Verify at `agent_before_settle`:** If the run is aborted, or the verifier budget is exhausted, stop and report. Otherwise run the verifier with a hard wall-clock timeout and bounded stdout/stderr capture.
4. **Pass:** Record the command as passed and settle without a model continuation. Say “configured verification passed,” not “the task is proven correct.”
5. **Fail with budget remaining:** Normalize and record the failure (exit code, signal/timeout, relevant output, and worktree/diff fingerprint), append actionable feedback, and request exactly one continuation at this boundary. Increment a **repair attempt** counter only when a failed verification actually causes a repair continuation.
6. **Fail with no progress:** If the same failure fingerprint recurs without a meaningful worktree/diff change, stop early and report no progress. A new model call is not progress by itself.
7. **Exhaustion/cancellation:** Stop with a clear status and diagnostics. Do not claim success, and do not silently retry after the user aborts.

### Limits and completion claims

- Three repair attempts can be a reasonable default cost ceiling for this project, but it is a heuristic. The sources support explicit stopping limits, not the number three. Make it configurable and report `initial verification + N repair attempts`, not simply “3 retries.”
- Keep separate budgets for: repair continuations, verifier wall time, total loop wall time, and (where measurable) model usage/cost. Pi exposes context usage but does not document a single extension-level total-cost budget in this API; usage accounting would need to be maintained by the extension/host and may be provider-dependent.
- Add a no-progress guard based on a stable failure fingerprint plus a worktree/diff fingerprint. Also stop on malformed verifier configuration, missing executable, timeout, signal termination, or repeated infrastructure failure; these are not ordinary code failures for the model to blindly repair.
- A green test suite covers only the configured command and its environment. It may miss requirements, untested paths, integration behavior, security properties, or regressions outside the command. Baseline failures, flaky tests, skipped tests, and tests that changed alongside production code should be surfaced rather than hidden behind a green final run.

### Cancellation and subprocesses

This is the largest implementation risk. Pi can suppress a requested continuation when the session is aborted during `agent_before_settle`, but the documented boundary event has no signal that an extension can rely on, and Pi’s `abort()` does not kill arbitrary child processes created by the extension. A real implementation should therefore:

- enforce a verifier timeout independently of the model loop;
- use a child-process/process-group termination strategy appropriate to the supported platforms;
- wire any available run signal when present, but not assume `ctx.signal` is defined at pre-settlement;
- ensure late verifier completion cannot request continuation after cancellation or after a newer run has begun; and
- test TUI Escape, RPC `abort`, process termination, timeout, and session shutdown explicitly.

If reliable subprocess cancellation cannot be demonstrated, the safer first version is a verifier that runs through a separately designed, cancellable tool/host boundary rather than an unbounded child process inside the settlement handler.

## Source comparison

| Source | Loop shape | Stop/budget behavior | What it contributes | What not to infer |
|---|---|---|---|---|
| Anthropic Building Effective Agents | Evaluator–optimizer; agents use environment feedback | Explicit stopping conditions recommended; no fixed attempt count | Clear evaluation criteria and measurable refinement are prerequisites | It does not prescribe three attempts or say tests prove completion |
| Official Claude Ralph plugin | Stop hook feeds the same prompt back | Unlimited by default unless max iterations supplied; exact completion promise; state/session guards | Concrete stateful stop-hook implementation and escape hatches | A model promise is not independent verification; Claude’s API is not Pi’s |
| Claude Code hooks docs | Stop/StopFailure hook boundary | `stop_hook_active`; eight-consecutive-continuation cap; user interrupts and API errors have distinct paths | Important cancellation/failure and loop-guard considerations | Product-specific cap/reset behavior does not carry over to Pi |
| Pi 1.5.2 docs/types/source | `agent_before_settle` can append entries and request one continuation | Abort suppresses continuation; unconditional continuation can loop; normal retries are separate | Exact integration seam and version-specific semantics | `agent_end` is not final; Pi retry max 3 is not a repair policy |

## Retrieval gaps and version caveats

- The Claude Code hooks page and Anthropic web article are live, unversioned web documents. The Claude Code runtime is not open source, so the exact implementation version behind the current hooks page could not be independently pinned here.
- The Ralph source is pinned to the official repository commit cited above; its behavior can change on later `main` commits.
- The local Pi installation is pinned by its package metadata to `@earendil-works/pi-coding-agent` **1.5.2** under the Node **24.11.1** mise installation. The installed package contains compiled JavaScript, declarations, and docs rather than the upstream TypeScript source tree. Any implementation should re-check these event and type contracts when Pi is upgraded.
- No claim was made that a verifier can distinguish all baseline failures or prove semantic task completion. Those are design goals requiring project-specific commands and policy.
