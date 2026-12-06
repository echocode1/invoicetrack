import type { Metadata } from 'next';
import { Landing } from '@invoicetrack/ui';
export const metadata: Metadata = { alternates: { canonical: '/' } };
export default function HomePage() {
  return <Landing />;
}
