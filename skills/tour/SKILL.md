---
name: tour
description: Walk the user through code inside their running Neovim, one slide at a time. Each slide is markdown shown in a read-only drawer under the file it describes, with the relevant lines highlighted. The slides are kept as a markdown deck that can be replayed later or used to explain the same thing to someone else. Use when the user asks to be walked through code, a flow or a setup in Neovim, says "tour", or asks for an explanation "in my editor". For a written document or a browser slide deck, use the explain skill.
user_invocable: true
---

# Tour

A tour is one markdown deck plus a player that shows it in the user's Neovim. The player opens a tab of its own, so the user's other tabs and windows are left alone.

```
<project>/.tour/<topic>.md          the deck
~/.claude/skills/tour/tour.lua      the player
~/.claude/skills/tour/nvim-socks.sh lists running Neovim instances
```

## Rules

- **Write the whole deck first.** The user steps through it with their own keys, so every slide has to exist before the tour starts. Plan the slides as one story, from the big picture down to the details.
- **The user sets the pace.** Show the title slide, say in one or two lines what the tour covers, and stop. Move to another slide only when the user asks ("next", "go to the gate slide"). Never paste slide content into chat.
- **The deck is the record.** When the user asks a question or wants more detail, answer briefly in chat and change the deck so it covers the answer, then show the slide that holds it:
  - *Already covered on another slide:* go to that slide. Improve it if it didn't answer the question well enough.
  - *Clarifies the current slide's point and still fits:* update the current slide and reshow it.
  - *A new point or a deeper level of detail:* insert a new slide directly after the slide it elaborates, and show it. The user's next step then carries on with the original story.
  - *A tangent that doesn't belong in the story:* add it at the end of the deck, after a slide titled "Asides", and show it.
  After any change, say what changed and where, for example: added "How comments are detected" after "A gate hands you a copy to edit"; the deck now has 14 slides and you are on slide 10.
- **Order is the story.** A slide's place in the file is its place in the tour; there is no other numbering. Don't write slide numbers in headings or in text. Refer to other slides by title, and show a slide by title after inserting, since numbers shift.
- **Keep slides short.** A slide should fit the drawer (about 18 lines) or need only a little scrolling: one point, a short table or one diagram.
- **Decks are never committed.** They go in `.tour/` at the project folder (the treework project folder if there is one, otherwise the working directory). If that folder is inside a git repository and `git check-ignore -q .tour` fails, add `.tour/` to that repository's `.git/info/exclude`. Don't edit `.gitignore`.
- **Claude and Neovim must be on the same machine.** The player reads the deck and the code from Neovim's own disk. If no Neovim is reachable, say so and stop.

## Workflow

1. **Find Neovim.** Run `~/.claude/skills/tour/nvim-socks.sh`. It prints `socket<TAB>cwd<TAB>note` per running Neovim. Use the one marked `same-tab`; otherwise the one whose cwd matches the project. If several fit or none does, ask.
2. **Write the deck** at `<project>/.tour/<topic>.md` (format below), all slides. Read the files first so every Showing line names real line numbers. If a deck for the topic already exists, ask whether to replay it, update it or replace it.
3. **Check it.** Run the `show` command from step 4 once for each slide and look for `missing` in the output, then go back to slide 1. Tell the user they may see the slides flash by.
4. **Show a slide:**

   ```sh
   nvim --server "$SOCK" --remote-expr \
     "luaeval('dofile(_A[1]).show(_A[2], _A[3])', ['$HOME/.claude/skills/tour/tour.lua', '$DECK', $N])"
   ```

   `$N` is a slide number, or part of a slide's title in quotes (`'gate hands you'`), which keeps working when slides are inserted.

   It prints a status line such as `slide 2/5: A run is a folder | path/to/file`. `missing <path>` in it means the Showing line names a file that doesn't exist: fix the slide.
5. **Before showing another slide,** check where the user is, since they can move on their own: replace `show(_A[2], _A[3])` with `status()`. It prints `slide 3/5 of <deck>` or `closed`.
6. **When the tour ends,** leave the tab open unless the user asks to close it (`close()`), and tell them where the deck is.

The user's controls, which you should tell them once at the start:

| Action | Keys or command |
| --- | --- |
| Next / previous slide | `,tn` / `,tp` anywhere, `n` / `p` in the drawer, or `:Tnext` / `:Tprev` |
| Jump to a slide | `:TourShow 4` |
| Close the drawer | `q` in the drawer |
| End the tour | `:TourClose` |

The drawer is read-only and locked to the slide: it can't be edited and no other file can be opened in it.

## Deck format

```markdown
# Title of the tour

One or two sentences on what it covers.

---

## A run is a folder

**Showing:** `~/.wf/runs/example/run.json` lines 9-10

Explanation in ordinary markdown: short paragraphs, a table, or a mermaid diagram.

---

## Next slide
```

- Slides are separated by a line containing only `---`.
- The first slide is the title slide, so the first content slide is 2. Don't number headings: the drawer's title bar shows the position (`3/5`).
- `**Showing:**` names the file to open above the drawer, in backticks, then optionally `lines` and the ranges to highlight (`9-10, 14, 35-38`). A path is absolute, starts with `~`, or is relative to the project folder (the parent of `.tour/`). A slide without a Showing line leaves the code window as it is.
- When a slide refers to lines, give the line numbers in the text too, so the deck still reads well outside Neovim.
- Mermaid blocks render as images in the drawer. Keep diagrams wide rather than tall (`flowchart LR`), and check a new diagram with `mmdc` if it doesn't appear.
- No emojis.
