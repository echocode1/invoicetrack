import type { Metadata } from 'next';
import { AuthPlaceholder } from '@/features/auth/AuthPlaceholder';
export const metadata: Metadata = { title: 'Log in', robots: { index: false } };
export default function Page() {
  return <AuthPlaceholder title="Log in" />;
}
