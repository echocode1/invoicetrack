import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Clients' };

export default function Page() {
  return (
    <ComingNext
      title="Clients"
      description="Keep every client in one place with their balance and billing history. Arrives in the next release."
    />
  );
}
