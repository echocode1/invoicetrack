import type { Metadata } from 'next';
import { StarterPage } from '@/features/starter/StarterPage';
export const metadata: Metadata = { title: 'System status', robots: { index: false } };
export default function StatusPage() {
  return <StarterPage />;
}
