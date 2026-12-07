/* Copyright (c) 2024-present Wayvo Corp. */

declare module 'react-syntax-highlighter' {
  const SyntaxHighlighter: React.ComponentType<Record<string, unknown>> & {
    registerLanguage: (name: string, lang: unknown) => void;
  };
  export const PrismLight: typeof SyntaxHighlighter;
}

declare module 'react-syntax-highlighter/dist/esm/languages/prism/jsx' {
  const lang: unknown;
  export default lang;
}
declare module 'react-syntax-highlighter/dist/esm/languages/prism/tsx' {
  const lang: unknown;
  export default lang;
}
declare module 'react-syntax-highlighter/dist/esm/languages/prism/typescript' {
  const lang: unknown;
  export default lang;
}
declare module 'react-syntax-highlighter/dist/esm/languages/prism/javascript' {
  const lang: unknown;
  export default lang;
}
declare module 'react-syntax-highlighter/dist/esm/languages/prism/markdown' {
  const lang: unknown;
  export default lang;
}
declare module 'react-syntax-highlighter/dist/esm/styles/prism/one-dark' {
  const style: Record<string, unknown>;
  export default style;
}
