import { DataStreamProvider } from '@wayvo-ai/core/ui/chat';

export default async function Layout({ children }: { children: React.ReactNode }) {
  return <DataStreamProvider>{children}</DataStreamProvider>;
}
