'use client';

import Box from '@mui/material/Box';
import Skeleton from '@mui/material/Skeleton';
import Typography from '@mui/material/Typography';

export type ServiceState = 'loading' | 'ok' | 'error';

export interface StatusRowProps {
  label: string;
  state: ServiceState;
  detail?: string;
}

const dotColor: Record<ServiceState, string> = {
  loading: 'text.disabled',
  ok: 'success.main',
  error: 'error.main',
};

export function StatusRow({ label, state, detail }: StatusRowProps) {
  return (
    <Box sx={{ display: 'flex', alignItems: 'center', gap: 1.5, py: 1.25 }}>
      <Box
        sx={{
          width: 9,
          height: 9,
          flexShrink: 0,
          borderRadius: '50%',
          bgcolor: dotColor[state],
        }}
      />
      <Typography variant="body1" sx={{ fontWeight: 600, minWidth: 96 }}>
        {label}
      </Typography>
      {state === 'loading' ? (
        <Skeleton width={160} />
      ) : (
        <Typography variant="body2" color={state === 'error' ? 'error' : 'text.secondary'}>
          {detail}
        </Typography>
      )}
    </Box>
  );
}
