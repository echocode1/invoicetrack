'use client';

import type { ReactNode } from 'react';
import { AppRouterCacheProvider } from '@mui/material-nextjs/v15-appRouter';
import { MotionConfig } from 'framer-motion';
import { QueryProvider } from '@invoicetrack/api-client';
import { AppThemeProvider } from '@invoicetrack/ui';
import { AuthProvider } from '@/features/auth/AuthProvider';

export function Providers({ children }: { children: ReactNode }) {
  return (
    <AppRouterCacheProvider options={{ enableCssLayer: true }}>
      <AppThemeProvider>
        <MotionConfig reducedMotion="user">
          <QueryProvider>
            <AuthProvider>{children}</AuthProvider>
          </QueryProvider>
        </MotionConfig>
      </AppThemeProvider>
    </AppRouterCacheProvider>
  );
}
