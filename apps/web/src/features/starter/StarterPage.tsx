'use client';

import Box from '@mui/material/Box';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { Logo, PageContainer, ThemeModeToggle } from '@invoicetrack/ui';
import { ApiStatusCard } from './ApiStatusCard';
import { ComponentsCard } from './ComponentsCard';
import { InvoicesDemoCard } from './InvoicesDemoCard';
import { LinksCard } from './LinksCard';

export function StarterPage() {
  return (
    <PageContainer>
      <Stack direction="row" justifyContent="space-between" alignItems="center">
        <Logo />
        <ThemeModeToggle />
      </Stack>

      <Box>
        <Typography variant="overline" color="primary">
          Starter
        </Typography>
        <Typography variant="h2" component="h1" sx={{ mt: 0.5, mb: 1 }}>
          Everything is wired up
        </Typography>
        <Typography variant="subtitle1" color="text.secondary" sx={{ maxWidth: 560 }}>
          The web app, the API and the database are talking to each other. This page goes away once
          the landing page lands.
        </Typography>
      </Box>

      <Box
        sx={{
          display: 'grid',
          gap: 3,
          gridTemplateColumns: { xs: '1fr', md: 'repeat(2, 1fr)' },
          alignItems: 'start',
        }}
      >
        <ApiStatusCard />
        <LinksCard />
      </Box>

      <InvoicesDemoCard />
      <ComponentsCard />
    </PageContainer>
  );
}
