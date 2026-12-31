import { defineConfig } from 'astro/config';
import mdx from '@astrojs/mdx';

export default defineConfig({
  site: 'https://__HOST__',
  server: { allowedHosts: ['.__PREVIEW_DOMAIN__'] },
  integrations: [mdx()],
});
