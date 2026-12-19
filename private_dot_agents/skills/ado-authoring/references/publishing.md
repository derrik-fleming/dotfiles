# Optional publishing

Use this branch only when the user requests publication of a draft.
A Markdown draft remains the fallback if publishing is unavailable.

## 1. Read-only preflight

- Establish the organization and project from user-supplied context,
  repository configuration, or configured defaults. Confirm ambiguous
  targets with the user; never infer a project from its name alone.
- Discover available tools and inspect their declared capabilities.
  A read-only ADO MCP connection cannot create items.
- Use an already configured write-capable integration, or an installed,
  authenticated Azure DevOps CLI. For CLI operation, load the
  `azure-devops-cli` skill and verify current command help. If unavailable,
  explain the blocker and retain the draft. Ask before installing tools,
  changing configuration, or starting authentication. Keep credentials
  out of drafts, commands shown to users, and repository files.
- With read-only calls, verify that the target project supports the exact
  selected type, `Work Item` or `Defect`. Inspect its field metadata,
  required fields, allowed values, and relevant process rules. Existing
  items can illustrate conventions but do not establish the schema.
- Map the Title and each field heading in the selected SKILL.md outline
  to its verified field reference name. Keep the team's dedicated fields
  separate rather than combining the draft into a generic description.
  If an expected field is missing or ambiguous, ask the user to confirm
  the mapping before proceeding. Respect each field's content format:
  convert Markdown to escaped HTML for HTML fields; use Markdown only
  where supported.
- Resolve missing required values with the user. Omit optional assignment,
  area, iteration, tags, priority, and severity unless supplied or approved.
  Disclose relevant server defaults. Keep unresolved authoring notes out
  of submitted fields unless the user approves including them.
- When useful and supported, search for likely duplicates and show matches;
  ask whether to proceed if a likely duplicate is found.

Done when the target, exact type, full field mapping, required values,
and available creation mechanism are known. If they cannot be verified,
stop with the draft and explain what is needed.

## 2. Confirmation gate

Show a publication preview containing:

- Organization URL and project.
- Exact type and title.
- Every field and value to be submitted, including rendered body content.
- Proposed links or attachments, if explicitly requested and supported.
- Known defaults or unresolved limitations that affect the created item.

Ask explicitly: "Create this <Work Item/Defect> in <project> now?"
Wait for an affirmative response to this preview. A request to revise,
an approval of prose, or permission to authenticate is not that response.
A changed target or payload requires a new preview and confirmation.

## 3. Create once and verify

Use the verified integration to create exactly the approved item. With
the CLI, the base command is:

```text
az boards work-item create --org <organization-url> --project <project> --type <exact-type> --title <title> --output json
```

Add the approved field values using the reference names established in
preflight and the CLI's verified `--fields` support. For Work Items, use
`--description` for the Description field when its mapping is verified;
keep Acceptance Criteria separate. For Defects, submit the dedicated
fields from the outline rather than supplying a generic description.
Pass the organization and project explicitly, even when defaults exist.
For complex or multiline content, use a safely constructed argument array
or the integration's structured parameters; do not interpolate ticket
text into executable shell code.

Treat creation and any requested links or attachments as separate
operations. Disclose such follow-up writes in the preview and perform
only approved operations. Never change an existing item as a substitute
for creating the approved one.

On success, read back the item and verify its type, title, submitted
fields, and requested links. Report its ID and URL and any differences
from the preview. If creation succeeded but readback or a follow-up write
failed, report the existing ID and partial outcome; do not create again.

If creation times out or returns an ambiguous error, creation status is
unknown. Search/read back before any retry to avoid duplicates. If the
result cannot be established, stop and ask the user to check ADO.
If creation was definitively rejected, preserve the draft, explain the
error, and obtain confirmation for any revised payload before retrying.

## References

- [Azure Boards CLI: add work items](https://learn.microsoft.com/en-us/azure/devops/boards/work-items/add-work-items?view=azure-devops&tabs=azure-devops-cli)
- [Azure CLI: boards work-item](https://learn.microsoft.com/en-us/cli/azure/boards/work-item?view=azure-cli-latest)
