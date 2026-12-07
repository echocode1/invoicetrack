'use client';

import type { ReactNode } from 'react';
import Box from '@mui/material/Box';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Typography from '@mui/material/Typography';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { AppHeader } from './AppHeader';

export interface AuthCardProps {
  title: string;
  description: string;
  children: ReactNode;
}

export function AuthCard({ title, description, children }: AuthCardProps) {
  return (
    <Box sx={{ minHeight: '100dvh', display: 'flex', flexDirection: 'column' }}>
      <AppHeader
        action={
          <ButtonLink href={ROUTES.login} variant="outlined" size="small">
            Log in
          </ButtonLink>
        }
      />
      <Container
        component="main"
        maxWidth="xs"
        sx={{ flex: 1, display: 'grid', alignContent: 'center', py: 4 }}
      >
        <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 }, display: 'grid', gap: 2 }}>
          <Box>
            <Typography variant="h3" component="h1">
              {title}
            </Typography>
            <Typography color="text.secondary" sx={{ mt: 0.75 }}>
              {description}
            </Typography>
          </Box>
          {children}
        </Paper>
      </Container>
    </Box>
  );
}
