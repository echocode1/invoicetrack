'use client';

import Box from '@mui/material/Box';
import Typography from '@mui/material/Typography';
import { Logo } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';

export function NotFoundPage() {
  return (
    <Box
      component="main"
      sx={{ minHeight: '100dvh', display: 'grid', placeItems: 'center', p: 3, textAlign: 'center' }}
    >
      <Box sx={{ display: 'grid', justifyItems: 'center', gap: 2, maxWidth: 420 }}>
        <Logo />
        <Typography variant="overline" color="primary" sx={{ mt: 2 }}>
          404
        </Typography>
        <Typography variant="h3" component="h1">
          Page not found
        </Typography>
        <Typography color="text.secondary">That page does not exist or has moved.</Typography>
        <ButtonLink href={ROUTES.home} variant="contained" sx={{ mt: 1 }}>
          Back to home
        </ButtonLink>
      </Box>
    </Box>
  );
}
