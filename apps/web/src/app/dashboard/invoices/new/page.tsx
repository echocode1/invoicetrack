import type { Metadata } from 'next';
import { Suspense } from 'react';
import { NewInvoicePage } from '@/features/invoices/InvoiceFormPage';

export const metadata: Metadata = { title: 'New invoice' };

export default function Page() {
  return (
    <Suspense>
      <NewInvoicePage />
    </Suspense>
  );
}
