export const entryCategories = ['featured', 'more'] as const;

export type EntryCategory = (typeof entryCategories)[number];

export const entryCategoryLabels: Record<EntryCategory, string> = {
  featured: 'Start here',
  more: 'More',
};
