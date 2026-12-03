---
name: linear-tickets
description: How to write Linear tickets - bullets, tables and diagrams over prose; small tickets carry full agent-pickup context, large ones stay high-level and say to break out subtickets. Use when creating or rewriting a Linear issue.
---

# Linear tickets

A ticket has two possible readers: a human deciding whether to pick it up, and an agent executing
it cold. Write for both — the human skims the shape, the agent needs nothing outside the ticket.

## First decide the altitude

| Scope | Ticket style |
|---|---|
| One sitting's work (a fix, one endpoint, one migration) | **Full-context ticket** — everything an agent needs to start without asking |
| Larger than one sitting, or the decomposition is not obvious | **High-level ticket** — outcome + constraints only, and the body must say: *"Break this out into subtickets before starting implementation."* Never fake precision about work not yet decomposed |

If you are unsure, it is high-level. A full-context ticket that turns out to be three tickets wastes
an agent's run; a high-level ticket costs one decomposition pass.

## Style — same rules as PR descriptions

- Bullets and tables over prose. A paragraph that can be a table is a table.
- Mermaid when the change involves flow, state, or sequence — Linear renders it.
- One idea per bullet. Lead with the outcome, not "We should...".
- No emojis.

## Full-context ticket structure

| Section | Contents |
|---|---|
| **Problem** | 1–3 bullets: what is wrong, the consequence, how it was found |
| **Where** | Table: file:line → what is there now. Paste the actual current code in a block — line numbers rot, code does not |
| **Fix** | Bullets: the intended change, decided design points, and what is explicitly out of scope |
| **Tests expected** | Bullets: the cases, including the regression case that fails today |
| **Conventions** | Point at the repo docs an agent must follow (`CLAUDE.md`, relevant `docs/spec/*`, skill names) and any baseline numbers (test counts) it must not regress |
| **Verification** | What "done" looks like: suites + counts, lint, and any manual check |

An agent should be able to implement from the ticket alone. If writing the ticket requires
investigation you have not done, do the investigation or write the high-level version — do not
guess file paths or code from memory.

## High-level ticket structure

- **Outcome**: what is true when this is done, in one or two bullets
- **Constraints / decisions already made**: so subtickets do not relitigate them
- **Known unknowns**: what the decomposition pass must answer
- The literal line: *"Break this out into subtickets before starting implementation."*

## Hygiene

- Title in the imperative, specific enough to stand alone in a board column.
- Link related PRs, spec sections, and sibling tickets by URL.
- If the ticket exists because of a review finding or incident, say where it came from — provenance
  tells the assignee how urgent and how load-bearing it is.
