# Editing __SITE_NAME__

__DESCRIPTION__

## Where things live

| To change | Edit |
| --- | --- |
| The welcome text | `src/content/pages/welcome.mdx` |
| An entry | a file in `src/content/entries/`; copy an existing one to add another |
| A quick link | `src/content/links.yaml`; each `id` must be unique |
| The page list in the header and on the home page | `src/data/nav.ts` |
| Colours, type and spacing | `src/styles/global.css` |

`src/content.config.ts` defines every field and its allowed values. Category names and labels are in `src/data/categories.ts`.

Put pictures in `src/assets/images/` and refer to them by a path relative to the content file:

```yaml
picture:
  src: ../../assets/images/example.jpg
  alt: What the picture shows
```

## Rules

- Copy goes in `src/content/`, not in components or pages.
- Check facts, hours and links against an official source.

## Check a change

```bash
npm install
npm run dev
npm run check
npm run build
```

Content that doesn't match the schema fails the build, and the error names the file and field.
