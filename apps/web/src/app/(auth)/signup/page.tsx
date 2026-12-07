import type { Metadata } from 'next';
import { AuthPage } from '@/features/auth/AuthPage';

export const metadata: Metadata = {
  title: 'Create your account',
  description: 'Create an InvoiceTrack account and send your first invoice.',
  alternates: { canonical: '/signup' },
};

export default function Page() {
  return <AuthPage mode="signup" />;
}
