import { defineCollection } from 'astro:content';
import { file, glob } from 'astro/loaders';
import { z } from 'astro/zod';
import { entryCategories } from './data/categories';

const link = z.object({
  label: z.string(),
  url: z.url(),
  official: z.boolean().default(false),
});

const pages = defineCollection({
  loader: glob({ pattern: '**/*.mdx', base: './src/content/pages' }),
  schema: z.object({
    title: z.string(),
  }),
});

const entries = defineCollection({
  loader: glob({ pattern: '**/*.mdx', base: './src/content/entries' }),
  schema: ({ image }) =>
    z.object({
      name: z.string(),
      category: z.enum(entryCategories),
      order: z.number().default(0),
      picture: z.object({ src: image(), alt: z.string() }).optional(),
      links: z.array(link).default([]),
    }),
});

const links = defineCollection({
  loader: file('./src/content/links.yaml'),
  schema: link.extend({
    group: z.string(),
    why: z.string(),
    order: z.number().default(0),
  }),
});

export const collections = { pages, entries, links };
