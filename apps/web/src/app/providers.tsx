'use client';

import type { ReactNode } from 'react';
import { AppRouterCacheProvider } from '@mui/material-nextjs/v15-appRouter';
import { QueryProvider, configureHttp } from '@invoicetrack/api-client';
import { AppThemeProvider } from '@invoicetrack/ui';

// Swap in a token getter here when auth lands
configureHttp({ baseURL: process.env.NEXT_PUBLIC_API_URL ?? 'http://localhost:4000/api' });

export function Providers({ children }: { children: ReactNode }) {
  return (
    <AppRouterCacheProvider options={{ enableCssLayer: true }}>
      <AppThemeProvider>
        <QueryProvider>{children}</QueryProvider>
      </AppThemeProvider>
    </AppRouterCacheProvider>
  );
}
