import type { Metadata } from 'next';
import { Suspense } from 'react';
import { EditInvoicePage } from '@/features/invoices/InvoiceFormPage';

export const metadata: Metadata = { title: 'Edit invoice' };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return (
    <Suspense>
      <EditInvoicePage id={id} />
    </Suspense>
  );
}
