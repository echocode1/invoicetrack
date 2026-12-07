import type { Metadata } from 'next';
import { AuthPage } from '@/features/auth/AuthPage';

export const metadata: Metadata = {
  title: 'Log in',
  description: 'Log in to your InvoiceTrack account.',
  alternates: { canonical: '/login' },
};

export default function Page() {
  return <AuthPage mode="login" />;
}
