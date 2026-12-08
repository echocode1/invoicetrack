import type { Metadata } from 'next';
import { Suspense } from 'react';
import { PublicInvoicePage } from '@/features/public/PublicInvoicePage';

export const metadata: Metadata = {
  title: 'Invoice',
  robots: { index: false, follow: false },
};

export default async function Page({ params }: { params: Promise<{ token: string }> }) {
  const { token } = await params;
  return (
    <Suspense>
      <PublicInvoicePage token={token} />
    </Suspense>
  );
}
