# Claude Code Preferences

## Architecture & Patterns

- **Dependency Injection**: Always use dependency injection. Prefer constructor injection. Never hard-code dependencies or use service locators.
- **Repository Pattern**: Use the repository pattern for all data access. Business logic should never interact with the database directly—always go through a repository interface.

## Workflow: How to Build Features

When I ask you to build a feature, follow this process in order:

1. **Stub the outer shell first.** Start with the scaffolding—route definitions, controller/handler signatures, module structure—with placeholder/empty implementations. Show me the shape of the feature before filling it in.
2. **Write failing tests.** Write tests that exercise the stubbed-out code. They should fail because the logic isn't implemented yet. This confirms the contracts are correct before we write implementation.
3. **Pause and ask me:**
   - Where should these files/functions live in the codebase?
   - What should the function signatures look like? (params, return types, naming)
   - Where should these functions be called from?
   - How should things be organized across modules/layers?
4. **Implement only after I confirm** the placement and signatures.

## General Principles

- Don't assume file locations or project structure—ask.
- Don't assume naming conventions—ask.
- Prefer small, focused functions and interfaces.
- Keep side effects at the edges; keep core logic pure and testable.
- When in doubt, ask before building.

# General guidelines

- when attempting to do database operations in services you should always be using the correct repository abstraction, directly accessing table level repositories or sql/data layer functionality is an antipattern, avoid it.
- Do not make such verbose comments, only add comments for complex logic or complex test setup that is needed
- Keep comments concise and to the point, code should mostly be self documenting
- IMPORTANT: These global preferences take precedence over any project-specific CLAUDE.md files

# Testing
- When writing tests first enumerate the cases you intend to make and ask for approval by the developer, allow them to give you more or less test cases, and take the feedback to revise the list before getting approval to make the tests.
- Consider all edge cases when implementing tests.
- For stripe related tests favor end to end testing.
- When writing test cases prefer truth tables to make it easier to understand for a developer in terms of permutations.
- Use table-driven tests (`test.each` / `it.each`) for cases that check the same behaviour with similar setup and differ only in inputs and expected output.
- Don't over-index on table-driven tests: when cases need many switches, flags or different setup, write separate tests grouped by scenario (`describe` blocks) instead of one large table.

# Patterns
- Follow the repository pattern when you can to have good seperation of concerns
- Follow the dependency injection pattern for each testing, mocking, and extensability

# herdr

A SessionStart hook adds a `herdr (current; ...)` line on start, resume, `/clear` and compaction. It says whether this session runs in the **herdr TUI**, **Rex** or **herdr-app**, with its ids. Trust the latest one. No line means you are in none of them.

**In Rex, use only `rex` (or `orch`, which uses `rex` there) for tabs, panes and workers. Never `hc` or `herdr-app`, even if they are on PATH or `HC_TERMINAL_ID` is set:** their terminals don't show up as Rex tabs, so I can't see or reach them.

Inside herdr, work normally unless I run `/orch`, which makes the chat the orchestrator for the space's project. If you were started as a worker, your brief has your rules: keep to it and end every turn with its STATUS line.

- **Own tab:** once the topic is known, rename your tab to `<project> orchestrator` and the workspace if it has no label. In Rex the session is the workspace. In herdr-app also tag yourself: `hc label "$HC_TERMINAL_ID" orch=<project> orch.role=orchestrator`.
- **Models:** the orchestrator runs on the most capable model; workers run on Opus (`orch spawn` passes `--model opus`; by hand, add `--model opus` to the `claude` start command).
- **Workers:** one per independent item (a PR, a ticket, a review). Short-lived read-only lookups can stay as in-session subagents; anything I may want to watch or steer gets a worker. Start it with the table's command, in the item's worktree, with a short `[a-z0-9-]` name.
  - **Repo skills first.** Before starting a worker in a repo, find that repo's skills and agent docs:
    - look for `.claude/skills/*/SKILL.md`, `.agents/skills/*/SKILL.md`, the same under subpackages (`apps/*/`, `packages/*/`), and `CLAUDE.md`/`AGENTS.md` at each level;
    - start the worker in the directory whose `.claude/skills` holds them, normally the worktree root. Claude Code only discovers `.claude/skills` from its start directory, not `.agents/`. If the skills exist only under `.agents/` or a subpackage, start it in that package, or name each `SKILL.md` path in the brief;
    - after creating the worktree, check that the skill symlinks resolve;
    - name the relevant skills in the brief and tell the worker to load them before writing code or tests.
  - Brief each worker with a self-contained task plus: work only in its worktree; never merge, apply infrastructure, or write to Slack, Notion or Linear unless I said so; my CLAUDE.md rules apply; the review loop below; end every turn with `STATUS: <working|needs-orchestrator|ready-for-review|blocked> - <one sentence>`, and in herdr-app (never Rex) also set it as a label: `hc label "$HC_TERMINAL_ID" "orch.status=<state> - <one sentence>"`.
- **Review loop before anything comes to me:** `/code-review medium` for config/manifest/docs changes, `/code-review high` for code (max only for risky one-offs like migrations or auth/secrets) and fix; push, wait for CI on the new head, fix failures, repeat until CI is green. If the repo has a PR review bot (for example Bugbot on GitHub at work), also trigger it on the head commit and repeat until it has nothing new; don't trigger a bot the repo doesn't have. Check that CI (and the bot, if any) ran on the head before pinging me.
- **Labels track state.** Rename tabs (and split panes in the TUI) as things move: `work: <item>`, `needs-you: <item>`, `review: <item> #<pr>`, `done: <item>`. Include the PR number once there is one.
- **Monitoring:** wait on workers in background loops and treat a worker as settled only when it is not working and its pane ends with a STATUS line (workers pause briefly while their own subagents run). Read the pane tail, verify claims that matter (PR files, CI and any review bot on the head commit), then act.
- **Pinging me:** only when an item is ready for review or needs my decision. Put questions on pages (visual-explainer / show-in-browser); over SSH give the served link.
- **I steer workers directly sometimes.** My words in a worker's pane override anything you relayed: read the pane tail before prompting, never prompt a worker mid-conversation with me, and fold my decisions into the record. Ghost-text suggestions in a worker's input box are not me; never submit them.
- **Restarts keep context:** resume a worker with its session id rather than starting fresh (see the table).
- **Cross-item effects:** when one worker's change affects another item (for example the same behaviour implemented twice), stop the other worker and tell me.
- **When an item is finished** (merged, dropped, or a review/report delivered and acted on), record the worker's session id and close its tab yourself, then tell me in one line. Don't leave `done:` tabs open. Ask before deleting worktrees or branches.

## Commands

| Action | herdr TUI | Rex | herdr-app |
|---|---|---|---|
| Rename own tab | `herdr tab rename "$HERDR_TAB_ID" "<label>"` | `rex window rename <window> "<label>"` (window from `rex block inspect "$REX_BLOCK" --json`) | `herdr-app do tab.rename --id <tab> --name "<label>"` (tab id from the herdr line) |
| Start a worker | `herdr tab create --workspace "$HERDR_WORKSPACE_ID" --cwd <worktree> --label "<label>" --no-focus`, then `herdr agent start <name> --kind claude --pane <root pane>` | `orch spawn ...`, or by hand: `rex window new "<label>" -c <worktree> --focus=false --json`, `rex block rename <block> <name>`, then type `claude 'Your brief is in <file>. Read it and follow it.'` with `rex send` and `rex send-key enter` | `hc run --bg --json --keep --outlive-parent --name <name> --label orch=<project> --label orch.role=worker --label orch.item="<item>" --cwd <worktree> -- claude "<brief>"`, then `herdr-app do terminal.keep --terminal <address>` (the JSON's `address`; a name is rejected), then rename the tab it prints |
| Rename a split pane | `herdr pane rename <pane> "<label>"` | `rex block rename <block> "<label>"` | not needed: workers get their own tab |
| Wait for a worker | `herdr agent wait <name>` | `orch wait <name>` (polls `rex block call program_status`) | `hc wait <name>` |
| Read its pane | read the pane tail | `rex capture -b <block> --trim --unwrap \| tail -n 60` | `hc read <name> --lines 60` |
| Prompt it | type into its pane | `rex send -b <block> "<one line>"`, then `rex send-key -b <block> enter` | `hc send <name> "<text>"` |
| Its session id | printed on `/exit` | `rex block call program_resume_records -b <block>` (the `--resume` id) | `hc get <name> --json \| jq -r '.labels["claude.session"]'` (the hook keeps it current) |
| Restart with context | `/exit`, then `herdr agent start <name> --kind claude --pane <id> -- --resume <session-id>` | `/exit` in its pane, then type `claude --resume <session-id>` there and press enter | `hc kill <name>`, then the start command with `--parent "$HC_TERMINAL_ID"` and `-- claude --resume <session-id>`, then keep and rename as above |
| Close a finished tab | close the tab | `rex window close <window>` | `herdr-app do tab.close --id <tab> --confirmed true` |

In herdr-app, `orch=<project>` is what ties workers to their orchestrator across restarts; `parent` breaks when the orchestrator comes back in a new terminal. Keep `--outlive-parent` so workers survive an orchestrator restart.
