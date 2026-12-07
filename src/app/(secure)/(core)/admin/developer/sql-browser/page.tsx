import { redirect } from 'next/navigation';
import { SQLBrowser } from '@wayvo-ai/core/ui/admin';
import { PageShell } from '@wayvo-ai/core/ui/components';
import { auth } from '@wayvo-ai/core/auth';
import { CORE_PERMISSIONS } from '@wayvo-ai/core/common';
import { authorize } from '@wayvo-ai/core/server';

export default async function SQLBrowserPage() {
  const session = await auth(true);

  if (!session) {
    redirect('/login');
  }

  if (!authorize(session, CORE_PERMISSIONS.sql.run)) {
    redirect('/access-denied?message=You do not have permission to use the SQL browser.');
  }

  return (
    <PageShell title="SQL Browser" noPadding mustBeTabletOrDesktop={false}>
      <SQLBrowser />
    </PageShell>
  );
}
