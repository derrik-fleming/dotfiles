---
name: ado-authoring
description: Draft Azure DevOps Work Item and Defect content from requests, conversations, code, or evidence. Use for writing or refining an ADO ticket, or publishing an approved draft.
---

# ADO authoring

Draft first; publish only through the confirmation gate in
[Publishing](references/publishing.md).

This team's process uses the literal types `Work Item` and `Defect`.
A Work Item describes planned work; a Defect describes observed behavior
that differs from the expected behavior. Preserve these names rather than
substituting User Story, Task, or Bug.

## 1. Establish the request

Use the command's selected type. Without one, propose the type supported by
the request and ask if the distinction is unclear.

Start from the arguments and existing conversation. Read supplied files,
screenshots, and referenced ADO items when accessible. Inspect relevant code
only when it helps establish scope or explain evidence. This workflow
authors a ticket; it does not implement the work or fix the defect.

Ask a small grouped set of questions only when answers materially change
the problem, intended outcome, scope, or reproducibility. Use the available
question tool when appropriate. Accept an incomplete report: identify
remaining unknowns instead of repeatedly interviewing the user.

Drafting does not require an ADO connection, organization, or project.
Use those details if supplied; otherwise leave them unspecified.

Done when the type and core problem are clear enough to draft, or the user
has asked for a best-effort draft with explicit unknowns.

## 2. Draft the selected type

Return copyable Markdown in the response. Save a file only when requested,
using the user's chosen destination or asking for one.

Separate confirmed facts, user-reported observations, and hypotheses.
For Work Items, use testable proposed acceptance criteria, identifying any
that introduce assumptions. Mark missing information as `Unknown` or
`Needs confirmation`.
Never invent reproduction steps, root causes, test results, affected
versions, links, or severity.

Keep the draft focused on one coherent item. If the request spans unrelated
items, propose a split and get agreement before drafting multiple items.

Use the selected outline below: the first heading is the Title, and each
second-level heading corresponds to one of the team's ADO fields. Keep all
field headings, marking unknown content explicitly. These display labels
do not establish API reference names; verify those before publishing.
Keep follow-up questions outside the copyable field content.

### Work Item outline

```markdown
# <Concise, outcome-focused title>

**ADO type:** Work Item

## Description
<Problem/context, desired outcome, and scope. Include known exclusions,
dependencies, and references when relevant.>

## Acceptance Criteria
- [ ] <Observable, verifiable completion condition.>
```

### Defect outline

```markdown
# <Concise title describing the observed failure>

**ADO type:** Defect

## Repro Steps
<Brief failure summary and known preconditions.>
1. <Reported steps in order, or Unknown if not provided.>

**Expected:** <Expected result and its source, or Needs confirmation.>
**Actual:** <Observed or reported result.>
<Include known impact, frequency, and reproduction evidence when relevant.>

## System / Environment Info
<Known platform, app/build version, configuration, and relevant conditions.>

## Root Cause / Investigation Results
<Known investigation findings, supporting evidence, and confirmed cause.
Label any suspected cause as a hypothesis. If unavailable: Unknown — no
investigation results provided.>

## Corrective Action / Actual Resolution
<Actions actually taken, the resulting behavior, and verification evidence.
If unavailable: Unknown — no actual resolution provided.>
```

For Defects, record completed investigation and resolution only when
supported by evidence. A proposed fix is not an actual resolution; keep it
separate and explicitly labeled as a proposal if the user requests it.
Missing investigation or resolution does not block drafting a new defect.

Describe impact in plain language. Set priority or severity only when the
user supplies a value or confirms a proposal using the team's scale.
Include a suspected cause only when useful, labeled as a hypothesis.

Done when the draft contains a clear title, the selected type, and all
fields from its outline, with unsupported claims removed or labeled.

## 3. Review and hand off

Present the draft and any consequential open questions. State
`Draft only — not created in ADO.`

Default to stopping here. Offer manual copy/paste or optional publishing;
approval of the wording alone is not permission to create an item.
If the user requests publication, read
[Publishing](references/publishing.md) and follow its preflight and
confirmation steps. Even an initial request to "create in ADO" must pass
that gate after the actual draft and target fields are shown.
