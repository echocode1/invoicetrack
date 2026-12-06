import type { Metadata, Viewport } from 'next';
import type { ReactNode } from 'react';
import InitColorSchemeScript from '@mui/material/InitColorSchemeScript';
import '@fontsource-variable/inter';
import { site } from '@/lib/site';
import { Providers } from './providers';

export const metadata: Metadata = {
  metadataBase: new URL(site.url),
  title: {
    default: 'InvoiceTrack: invoicing and payment tracking for freelancers',
    template: '%s | InvoiceTrack',
  },
  description: site.description,
  openGraph: { siteName: site.name, type: 'website', locale: 'en_NG' },
  twitter: { card: 'summary_large_image' },
};
export const viewport: Viewport = {
  themeColor: [
    { media: '(prefers-color-scheme: light)', color: '#f6f7f9' },
    { media: '(prefers-color-scheme: dark)', color: '#0b0f14' },
  ],
};
export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en" suppressHydrationWarning>
      <body>
        <InitColorSchemeScript attribute="data" modeStorageKey="invoicetrack-mode" />
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
