# Owner handover: sf1-engine capture-map entry

This record hands over the exact command and entry to enable capture for `sf1-engine`. Applying
it is the owner's action — this task does not edit `~/.sapience/config.json` and has not done
so (see "Verification that the file was not touched" below).

## The command

```bash
sapience projects on ~/Projects/Sapience/sf1-engine
```

This calls `projects_cli` (`upload.py:1198`), which resolves the path, calls
`sapience_capture.set_project()`, writes the entry below into `~/.sapience/config.json`'s
`capture.projects` array, and — as the last line of every `sapience projects ...`
invocation — runs the capture-sync check described in `docs/sapience.md`'s "Linked repositories
and the capture map" section, so the app-side capture panel is reconciled in the same call.

## The equivalent config.json entry

```json
{
  "path_prefix": "/home/benjamin/Projects/Sapience/sf1-engine",
  "name": "sf1-engine",
  "target": "personal",
  "enabled": true
}
```

The CLI assigns `"personal"` by default (`project_entry()`'s own `target=PERSONAL` default
parameter in `sapience_capture.py`), so no follow-up `sapience projects target ...` call is
needed to reach this entry.

## Why `target: "personal"`, justified from the client source

`_TARGET_RE` in `sapience_capture.py` (line 46) admits only two shapes:
`personal` or `company:<slug>`. `targets_for(company=None)` (line 283) is the function that
decides which of those a chooser may ever offer: it always includes `personal`, and appends a
`company:<slug>` choice only when it is called with a real company slug — which, in
`render_chooser()`/`apply_answer()` (lines 391, 420), comes from the account's own invite data,
not from anything typed at the prompt. `~/.sapience/config.json` on this machine carries no
`company_token`, `company_project`, or `company_org` key at all, and every one of its existing
twelve `capture.projects` entries already reads `"target": "personal"` — none uses a
`company:<slug>` value.

The conclusion holds even considering that `sf1-engine` is a repository linked to a project
shared with other people at the application layer: `"company:<slug>"` is not an available value
on this account today regardless of who else works in that repository, because the chooser never
offers it without an invite-carried company slug this account's config does not have. `"personal"`
is therefore the only honest value for this entry — not a convention choice, an account-state
fact.

## Timing caveat

Run the command outside any window where an extraction holds `.run.lock`. See
`docs/sapience.md`'s existing "One bootstrap at a time, and never during a switch" section for
the full lock-contention narrative; this record does not restate or assert new lock behavior
beyond pointing at it.

## Content-profile implication

`docs/sapience.md`'s "The work/personal classifier is off" section names "adding a captured
folder with a materially different work/personal content profile" as the trigger to revisit
`programs.sapience.sessionClassifier = false`. `sf1-engine` — a repository linked to a project
shared with other people — is exactly that kind of change: its content profile is not
necessarily the same as this machine's four already-enabled folders (`nvim`, `dotfiles`, `abood`,
`sapience-app`), all of which read as a single person's personal/work mix today. Enabling capture
for `sf1-engine` is therefore the owner's decision to make together with whether to revisit the
classifier default — not a decision this task makes on the owner's behalf.

## Verification that the file was not touched

```bash
jq -r '.capture.projects[] | "\(.name)|\(.enabled)|\(.target)"' ~/.sapience/config.json
```

returns the same twelve entries this task found before making any edit — `BimodalLogic`,
`.dotfiles`, `Vision`, `Theory`, `Wedding`, `PossibleWorlds`, `nvim`, `PersonalWebsite`,
`Applications`, `Verification`, `abood`, `sapience-app` — every one still `target: "personal"`,
four of them (`.dotfiles`, `nvim`, `abood`, `sapience-app`) `enabled: true` and the rest `false`,
with no `sf1-engine` entry among them. (Note: the task description's own count of "four" names
the *enabled* subset, not the total entry count — the map holds twelve entries today, four
enabled; this record states both numbers precisely so neither is read as the other.)

## Which of held task 148's items this discharges

Checked directly against `specs/TODO.md` rather than assumed: the grant-count correction
(eleven stated in `docs/sapience.md` vs. seven real) belongs to task 145's own item 4 — the
EXPANDED parent task, not 148 — and task 147's Phase 1 is what discharges it (`docs/sapience.md`
now reads "seven" in all three sites). Task 148's own item 4 ("Confirm the documented capture
policy still holds against the new client: a link file does not imply capture, so a linked
repository absent from `capture.projects` must still send nothing from its hooks and be skipped
by sync") is the one that depends on this task's ruling: task 147's Phase 2 is what states that
ruling in `docs/sapience.md`, so 148's item 4 can cite it directly rather than re-deriving it once
148 is unheld. No edit was made to task 148's or task 145's own state or description from here.
