import type { Metadata } from 'next';
import { AuthPlaceholder } from '@/features/auth/AuthPlaceholder';
export const metadata: Metadata = { title: 'Create your account', robots: { index: false } };
export default function Page() {
  return <AuthPlaceholder title="Create your account" />;
}
