import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Invoices' };

export default function Page() {
  return (
    <ComingNext
      title="Invoices"
      description="Create, send and track invoices. Line items, tax, PDF export and status changes arrive in the next release."
    />
  );
}
