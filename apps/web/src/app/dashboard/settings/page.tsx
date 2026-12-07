import type { Metadata } from 'next';
import { ComingNext } from '@/features/dashboard/ComingNext';

export const metadata: Metadata = { title: 'Settings' };

export default function Page() {
  return (
    <ComingNext
      title="Settings"
      description="Business profile, default terms and password changes arrive in the next release."
    />
  );
}
