import type { Metadata } from 'next';
import { InvoicesPage } from '@/features/invoices/InvoicesPage';

export const metadata: Metadata = { title: 'Invoices' };

export default function Page() {
  return <InvoicesPage />;
}
