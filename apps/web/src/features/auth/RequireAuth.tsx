'use client';

import { useEffect, type ReactNode } from 'react';
import { useRouter } from 'next/navigation';
import Alert from '@mui/material/Alert';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import CircularProgress from '@mui/material/CircularProgress';
import Stack from '@mui/material/Stack';
import { ROUTES } from '@/lib/routes';
import { useAuth } from './AuthProvider';
import { SlowServerHint } from './SlowServerHint';

export function RequireAuth({ children }: { children: ReactNode }) {
  const { status, retry } = useAuth();
  const router = useRouter();

  useEffect(() => {
    if (status === 'anonymous') router.replace(ROUTES.login);
  }, [status, router]);

  if (status === 'authenticated') return <>{children}</>;

  return (
    <Box sx={{ minHeight: '100dvh', display: 'grid', placeItems: 'center', p: 3 }}>
      {status === 'unreachable' ? (
        <Stack spacing={2} sx={{ maxWidth: 420 }}>
          <Alert severity="warning">
            We could not reach the server. You are still signed in. Try again in a moment.
          </Alert>
          <Button variant="contained" onClick={retry}>
            Try again
          </Button>
        </Stack>
      ) : (
        <Stack spacing={2} sx={{ alignItems: 'center' }}>
          <CircularProgress aria-label="Loading your account" />
          <SlowServerHint active={status === 'loading'} />
        </Stack>
      )}
    </Box>
  );
}
