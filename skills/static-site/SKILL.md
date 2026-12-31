---
name: static-site
description: Build a small static website from idea to live URL with Astro, typed content collections, a deliberate visual design (through the frontend-design skill) and the Gitea, Flux and Cloudflare deploy pipeline. Use whenever the user wants to make a new static or content site, such as a trip guide, event or wedding page, portfolio, landing page, blog, docs or family info site, or says "make a site like the Farrows one", even if they don't mention Astro or a skill. Also use to restructure an existing static site so its content can be edited without touching components. Not for apps that need a server, accounts or a database, or for one-off HTML explainers (use explain).
user_invocable: true
---

# Static site

The aim is a site whose owner can change any text by editing a Markdown or YAML file, whose look was chosen for its subject, and which deploys itself on push. The method comes from the Farrows in SF trip guide, including what went wrong there.

Work through the steps in order. For a change to an existing site, start at the step that applies and keep its design.

## 1. Brief

Get these from the request and the repo first, then ask about the rest in one go:

- Who reads it, on what device, and what they need to do with it.
- Whose voice it is in. First person from the owner reads far warmer than neutral copy on a personal site.
- The facts only the owner knows: dates, opinions, recommendations, things to warn about.
- Public or shared by link. Shared by link means `noindex`, which only keeps it out of search. Anyone with the URL can read it, so raise it if the content includes addresses, travel dates or children's details.
- Where it will be hosted, and the hostname.

Write `docs/plan.md`: goal, audience, pages with their purpose, content that must appear, what is out of scope, and acceptance criteria. Leave the look out of it, because step 4 decides that. Show the user the page list and content types before building: these are expensive to change later.

## 2. Scaffold

Copy the starter, including its dotfiles, into the new or empty repo:

```bash
cp -R ~/.claude/skills/static-site/assets/template/. <repo>/
cd <repo>
grep -rl '__[A-Z_]*__' . --exclude-dir=node_modules --exclude-dir=.git
npm install astro@latest @astrojs/mdx@latest
npm install -D @astrojs/check@latest typescript@5
npm run build
```

Replace every placeholder the `grep` finds: `__APP__` (package name), `__SITE_NAME__`, `__DESCRIPTION__`, `__HOST__` (no scheme) and `__PREVIEW_DOMAIN__` (the `domain` in `~/.config/dev-preview/config.json`; delete that `server` line if there isn't one). Commit the lockfile, since the container build uses `npm ci`. The starter's layout sets `noindex`; remove that tag if the site is public.

If a new Astro major breaks the starter, follow its migration guide and fix the starter too.

| Starter file | Role |
| --- | --- |
| `src/content.config.ts` | Schemas, the source of truth for what content may contain |
| `src/content/` | All copy |
| `src/data/nav.ts` | The one page list, used by both the header and the home page |
| `src/layouts/BaseLayout.astro` | Head, header, footer |
| `src/styles/global.css` | Design tokens and base styles, neutral until step 4 |
| `src/pages/404.astro` | Real not-found page |
| `AGENTS.md`, `CLAUDE.md` | Editing guide for people and agents |

## 3. Model the content

Replace the sample `entries` and `links` collections with the site's own types. Pick the shape by what an item is:

- **It has prose:** one `.mdx` file per item, loaded with `glob()`. Structured fields go in the frontmatter and the prose in the body.
- **It is a row in a list** (links, dates, prices, travel times): one YAML file for the whole list, loaded with `file()`. A file per row is tedious to edit.

Then:

- Keep copy out of components and pages. Section headings and page intros can stay in the page.
- Use `z.enum` for anything that drives grouping or colour, so a typo fails the build instead of making an item vanish. Record each enum's display labels in one place and render every value.
- Use `image()` for pictures so Astro checks and optimises them, and make alt text required when there is a picture.
- Give items an `order` field where the sort order matters.
- Mark official links, and prefer them for hours, tickets and prices. Check that each link opens. Never invent facts, hours or URLs; list what you couldn't confirm for the user.

Write real content before designing. Placeholder text hides the long title and the missing photo that break a layout.

## 4. Design with the frontend-design skill

Load `frontend-design:frontend-design` with the Skill tool before writing any CSS or styled component, and follow its process. Give it the brief and the real content from steps 1 and 3. If it isn't installed, say so and offer to continue without it.

- **Start from this subject.** Don't reuse the Farrows look. Cream paper, a display serif and an orange accent suited a golden-hour San Francisco brochure, but `frontend-design` lists that same combination as a generic default.
- **Show it before spreading it.** Build the home page and one content page in the chosen direction, take phone and desktop screenshots, and if the `dev-preview` skill is installed, use it to give the user a link, since they are usually on another device. Get their reaction before styling the rest.
- **Put the decisions in tokens.** Colours, type, spacing and radii become custom properties in `global.css`. Component `<style>` blocks use the tokens, not raw values.
- **Then lock it.** Once the user approves, record in `AGENTS.md` that the design is locked: later edits reuse existing components and don't restyle. Without that note, each content edit drifts the look a little.

## 5. Build the pages

- Pages query collections, sort and group. Components take props and render. Add a component when a pattern appears twice.
- Add every page to `src/data/nav.ts`. Farrows kept the header and home page lists separately, and a new page went missing from one.
- Ship no client JavaScript unless something needs it. Use a static image or link before an interactive map. If a map earns its place, use Leaflet with real boundary data, load it only on that page, and credit the data source.
- External links open in a new tab with `rel="noopener noreferrer"` and look external.
- Pictures belong in `src/assets/images/`, not `public/`, so they get resized. For stock photos, use freely licensed ones, record the author, licence and source page, and show the credit where the licence requires it. A download script should identify itself with a generic client name, never the user's email or name.

## 6. Check it

1. `npm run check` and `npm run build` pass.
2. Look at every page at about 390px and 1280px wide with the `run` skill or a browser. Look for sideways scrolling, cropped faces and long titles.
3. Tab through a page: focus is visible and the order makes sense. Text contrast is at least 4.5:1.
4. Every internal and external link resolves.
5. Go through the acceptance criteria in `docs/plan.md` one by one.

## 7. Deploy

Skip this if the user only wants it local, or follow their host's own process if it lives elsewhere.

For `*.taranpabla.com` and the home cluster, the runbook is `docs/deploy-astro-site.md` in the `pi_cluster` repo (`~/Repos/pi_cluster`). Fetch first and read it from `origin/master`, because the local checkout is often behind:

```bash
git -C ~/Repos/pi_cluster fetch
git -C ~/Repos/pi_cluster show origin/master:docs/deploy-astro-site.md
git -C ~/Repos/pi_cluster show origin/master:docs/build-cloud.md
```

Take the Dockerfile, nginx config, workflows and manifests from there, with these changes:

- **Not found:** the runbook's `try_files` ends in `/index.html`, so a mistyped URL shows the home page with a 200. End it in `=404` and add `error_page 404 /404.html;`.
- **Node version:** use a current LTS image that the installed Astro supports, not the runbook's `node:20`.
- **npm cache:** use `RUN --mount=type=cache,target=/root/.npm npm ci` so rebuilds don't download everything again.
- **Builder:** `build-cloud.md` covers building on Docker Build Cloud, which Farrows moved to. Use it if the user's other current sites do.

Build the image and test it locally before pushing. Expect 200, 200 and 404, with no redirects:

```bash
docker build -t <app> . && docker run -d --rm --name <app>-check -p 8080:80 <app>
for p in / /<page> /no-such-page; do curl -s -o /dev/null -w "%{http_code} %{redirect_url} $p\n" localhost:8080$p; done
docker stop <app>-check
```

Pushing `main` publishes the site, the cluster change goes to a second repo, and the Docker Hub repo, CI secrets and Cloudflare hostname are manual. Tell the user which of these are theirs, and get their go-ahead before pushing either repo.

Commits must follow Conventional Commits. CI rejects others, and only `feat:` and `fix:` deploy, so a content edit committed as `docs:` or `chore:` never goes live.

## 8. Hand over

- Finish `AGENTS.md`: a table of "to change this, edit that", the voice, the design lock, how to verify and how a change reaches the site. Keep `CLAUDE.md` as a pointer to it.
- Point to `src/content.config.ts` for fields and allowed values instead of copying them. Farrows listed them in two guides, and both fell behind the schema.
- Prove the guide works: add one item by following only `AGENTS.md`, build, then remove it.
- Tell the user the URL, how to make their most likely edit, and anything you couldn't confirm.
- If the site is for an event, ask what should happen to it afterwards. Taking it down means removing its cluster app and Cloudflare hostname.
