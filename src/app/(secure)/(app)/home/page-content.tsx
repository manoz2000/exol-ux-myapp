/* Copyright (c) 2024-present Wayvo Corp. */

'use client';

import { showError, showSuccess } from '@wayvo-ai/core/ui/notifications';
import { useClientSession } from '@wayvo-ai/core/ui/providers';
import { Check, Copy } from 'lucide-react';
import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { APP_DESCRIPTION, APP_NAME } from '@/lib/common/ui-constants';

interface ExamplePrompt {
  title: string;
  /** What the developer pastes into Claude Code. Parts in <angle brackets> are theirs to fill in. */
  prompt: string;
}

/**
 * Starting points for the developer building the app with Claude Code, in the order a new app needs them. They are
 * the prompt templates of the walkthrough (docs/onboarding/Build your first ExolUX app.md, phase 1), which the
 * `exol-ux-first-app` skill leads step by step. Template content: this page goes when the app gets a landing page
 * of its own (the last card).
 */
const EXAMPLE_PROMPTS: ExamplePrompt[] = [
  {
    title: 'Start the walkthrough',
    prompt:
      'Walk me through building my first ExolUX app. Use the exol-ux-first-app skill, work out which step I am on, ' +
      'and stop after each step so I can look at the result.',
  },
  {
    title: 'Rename the app',
    prompt:
      'This repository is a fresh copy of the ExolUX template. Turn it into my app by following "Starting a new app ' +
      'from this template" in .cursor/rules/project.mdc, steps 1 to 4: package name <exol-ux-name>; app id <appId>; ' +
      'display name <App Name>; description "<one line>"; database schema <schema>. Run pnpm test --run and keep ' +
      'going until the placeholder test and the app-id test pass.',
  },
  {
    title: 'Tables and sample data',
    prompt:
      'Add a migration that creates the table <table>: id (uuid primary key), <column (type), …>, plus the standard ' +
      'audit columns this codebase uses. Seed about <N> rows and make the seed safe to re-run. Create the file with ' +
      'the migrate script, then run the migration on my local database and show me the row counts.',
  },
  {
    title: 'Permissions',
    prompt:
      'Add permissions for <things> to src/lib/common/permissions.ts: a new category "<Category>" with one ' +
      'resource, <things>, and three permissions: view, edit and export. Admins and app admins get all three by ' +
      'default. Then generate the grants migration with `pnpm wayvo grants:new`, run it on my local database and ' +
      'show me the grants.',
  },
  {
    title: 'DataSources',
    prompt:
      'Create a DataSource for the table <table> in a module called <module>: read needs P.<things>.view, writes ' +
      'need P.<things>.edit, export needs P.<things>.export. Add a searchText-style attribute for one free-text ' +
      'search across <columns>. Register it so the app serves it, and add a test for the definition.',
  },
  {
    title: 'Navigation and a list page',
    prompt:
      'Add a sidebar group "<Group>" with a page "<Things>" at /<group>/<things> that requires P.<things>.view, ' +
      'and build the list page there on the <DataSourceId> DataSource: a store hook, table columns and ' +
      "core's PageLayoutTemplate. Columns: <columns>. Users with P.<things>.edit can add and edit in the side " +
      'sheet form.',
  },
  {
    title: 'Replace this page',
    prompt:
      'Build an overview page at /<group>/overview and make it the landing page instead of this home page: ' +
      '<what its users need to see first>. One server action returns all of it in one call, and every number ' +
      'links into the <things> list filtered to what it counts.',
  },
  {
    title: 'Check the work',
    prompt:
      'Open the page you just built in a real browser at 1440 × 900 and at 390 × 844, look at a screenshot of ' +
      'each, compare every number on it with a SQL count, and fix what you find. Then run typecheck, format, lint ' +
      'and the tests.',
  },
];

function greetingFor(hour: number): string {
  if (hour < 12) return 'Good morning';
  if (hour < 18) return 'Good afternoon';
  return 'Good evening';
}

/** The first name to greet with: from the display name, else the part of the user name before any "@" or ".". */
function firstNameOf(name: string | null | undefined, userName: string): string {
  const source = name?.trim() || userName.split('@')[0].split('.')[0];
  const first = source.split(/\s+/)[0] ?? '';
  return first.charAt(0).toUpperCase() + first.slice(1);
}

function ExamplePromptCard({ title, prompt }: ExamplePrompt) {
  const [copied, setCopied] = useState(false);

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(prompt);
      setCopied(true);
      showSuccess('Prompt copied');
      setTimeout(() => setCopied(false), 2000);
    } catch {
      showError('Could not copy the prompt. Select the text and copy it instead.');
    }
  };

  return (
    <div className="flex flex-col gap-3 rounded-xl border bg-card p-5 shadow-xs">
      <div className="flex items-center justify-between gap-2">
        <h3 className="font-medium text-foreground">{title}</h3>
        <Button variant="ghost" size="sm" onClick={handleCopy} aria-label={`Copy the prompt: ${title}`}>
          {copied ? <Check className="size-4" aria-hidden /> : <Copy className="size-4" aria-hidden />}
          {copied ? 'Copied' : 'Copy'}
        </Button>
      </div>
      <p className="rounded-lg bg-muted px-3 py-2.5 font-mono text-muted-foreground text-xs leading-relaxed">
        {prompt}
      </p>
    </div>
  );
}

/** The template's landing page: a welcome, and example prompts for the developer who is about to build the app. */
export default function PageContent() {
  const session = useClientSession();

  const now = new Date();
  const firstName = firstNameOf(session.name, session.userName);
  const today = now.toLocaleDateString(undefined, { weekday: 'long', month: 'long', day: 'numeric' });

  return (
    <div className="scrollbar-thin scrollbar-track-transparent scrollbar-thumb-muted-foreground/20 hover:scrollbar-thumb-muted-foreground/40 h-full overflow-y-auto">
      <div className="mx-auto flex w-full max-w-5xl flex-col gap-8 p-6 sm:p-8">
        {/* Same artwork as the sign-in page: dark in both themes, so the text on it is always white. */}
        <section className="relative overflow-hidden rounded-2xl bg-[#34373F] px-8 py-12 text-white shadow-lg sm:px-12 sm:py-16">
          <div
            aria-hidden
            className="pointer-events-none absolute inset-0 bg-[url('/images/hero-bg.png')] bg-center bg-cover bg-no-repeat"
          />
          <div
            aria-hidden
            className="pointer-events-none absolute inset-0 bg-[radial-gradient(circle_at_85%_30%,rgb(255_242_4/0.28),transparent_55%)]"
          />
          <div className="relative flex max-w-2xl flex-col gap-4">
            <p className="font-medium text-sm text-white/70 uppercase tracking-widest">{today}</p>
            <h1 className="font-title-medium text-4xl leading-tight sm:text-5xl">
              {greetingFor(now.getHours())}
              {firstName ? `, ${firstName}` : ''}
            </h1>
            <p className="text-lg text-white/85">
              Welcome to <span className="font-semibold text-[#fff200]">{APP_NAME}</span>. {APP_DESCRIPTION}
            </p>
          </div>
        </section>

        <section className="flex flex-col gap-4">
          <div className="flex flex-col gap-1">
            <h2 className="font-medium text-muted-foreground text-sm uppercase tracking-widest">
              Build it with Claude
            </h2>
            <p className="text-muted-foreground text-sm">
              This app has no pages of its own yet. The first card starts the step-by-step walkthrough (
              <code>docs/onboarding/Build your first ExolUX app.md</code>); the others are single steps from it. Paste
              one into Claude Code and replace the parts in &lt;angle brackets&gt;.
            </p>
          </div>
          <div className="grid grid-cols-1 gap-4 md:grid-cols-2">
            {EXAMPLE_PROMPTS.map((example) => (
              <ExamplePromptCard key={example.title} {...example} />
            ))}
          </div>
        </section>
      </div>
    </div>
  );
}
