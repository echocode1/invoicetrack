'use client';

import type { ReactNode } from 'react';
import Container from '@mui/material/Container';

export function PageContainer({ children }: { children: ReactNode }) {
  return (
    <Container
      maxWidth="lg"
      component="main"
      sx={{ py: { xs: 4, md: 6 }, display: 'grid', gap: { xs: 3, md: 4 } }}
    >
      {children}
    </Container>
  );
}
