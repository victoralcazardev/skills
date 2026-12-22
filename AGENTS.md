# skills

Public repository of portable agent skills. `README.md` explains the skills, `SCOPE.md` what belongs here.

- **Everything here is published.** No personal paths, account or provider names, model pools or client
  data, in files or commit messages. Personal settings live in `~/.config/skills/`. The tests scan files
  for known leaks, but not commit messages.
- **Edits are live at once.** The user's harnesses link to `skills/<name>/` in this checkout, so every
  session reads a half-finished edit. Do larger changes in a worktree.
- **Gate:** `bash tests/run-all.sh`, fully offline. CI also runs `shellcheck -S warning` over `scripts/` and
  `skills/*/scripts/`. Suites that need `bwrap` skip themselves without it, so read the output before
  calling it green.
- **A behaviour change in a script needs its test** in `tests/`. Tests replace the model CLIs with fakes and
  never call a real one.
- **Keep the pair in sync:** the frontmatter of `SKILL.md` and `agents/openai.yaml`.
  `tests/check-skills.sh` has the exact rules.
- `ask-juniors` and `seniors-council` run `../ask-seniors/scripts/consult.sh`: changing its flags or exit
  codes changes all three.
- `consult.sh` must stop when `bwrap` is missing. Never add a fallback that runs a model without the jail.
