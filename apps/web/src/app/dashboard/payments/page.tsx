import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Payments' };

export default function Page() {
  return (
    <ComingNext
      title="Payments"
      description="Record payments and take them online with Paystack. Arrives in the next release."
    />
  );
}
