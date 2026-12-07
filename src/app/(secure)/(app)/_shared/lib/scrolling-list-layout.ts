/* Copyright (c) 2024-present Wayvo Corp. */

/**
 * `classNames` for a list page with tall cards above its table. Above the phone breakpoint core's page layout pins
 * every section and only the table flexes, so on a short window the cards leave the table no height and nothing
 * scrolls. With these the page scrolls as a whole at every width and the table keeps a screenful of rows; on a tall
 * window nothing changes. Setting them turns off core's phone layout, so its classes are restated here.
 */
export const SCROLLING_LIST_LAYOUT = {
  root: 'overflow-y-auto overflow-x-hidden max-md:pb-20 scrollbar-thin scrollbar-track-transparent scrollbar-thumb-muted-foreground/20 hover:scrollbar-thumb-muted-foreground/40',
  content: 'min-h-[28rem] max-md:h-full max-md:flex-none',
};
