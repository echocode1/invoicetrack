'use client';

import type { ReactNode } from 'react';
import Link from 'next/link';
import Box from '@mui/material/Box';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Toolbar from '@mui/material/Toolbar';
import { Logo, ThemeModeToggle } from '@invoicetrack/ui';
import { ROUTES } from '@/lib/routes';
import { site } from '@/lib/site';

export function AppHeader({ action }: { action: ReactNode }) {
  return (
    <Box component="header" sx={{ pt: 2 }}>
      <Container>
        <Paper variant="panel" sx={{ px: 1.5 }}>
          <Toolbar variant="dense" disableGutters sx={{ gap: 1.5 }}>
            <Box sx={{ flexGrow: 1 }}>
              <Link
                href={ROUTES.home}
                aria-label={`${site.name} home`}
                style={{ display: 'inline-flex', color: 'inherit', textDecoration: 'none' }}
              >
                <Logo name={site.name} />
              </Link>
            </Box>
            <ThemeModeToggle />
            {action}
          </Toolbar>
        </Paper>
      </Container>
    </Box>
  );
}
