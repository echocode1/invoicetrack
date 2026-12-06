'use client';

import Box from '@mui/material/Box';
import Typography from '@mui/material/Typography';

export function Logo({ size = 28 }: { size?: number }) {
  return (
    <Box sx={{ display: 'inline-flex', alignItems: 'center', gap: 1.25 }}>
      <Box
        component="svg"
        viewBox="0 0 32 32"
        width={size}
        height={size}
        aria-hidden
        sx={{ color: 'primary.main' }}
      >
        <rect width="32" height="32" rx="9" fill="currentColor" />
        <path
          d="M10 8.5h9l4 4V23a1.5 1.5 0 0 1-1.5 1.5h-11A1.5 1.5 0 0 1 9 23V10a1.5 1.5 0 0 1 1-1.5Z"
          fill="none"
          stroke="var(--mui-palette-primary-contrastText)"
          strokeWidth="1.8"
          strokeLinejoin="round"
        />
        <path
          d="M12.5 17.5l2.2 2.2 4.3-4.6"
          fill="none"
          stroke="var(--mui-palette-primary-contrastText)"
          strokeWidth="1.8"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </Box>
      <Typography variant="h5" component="span" sx={{ lineHeight: 1 }}>
        InvoiceTrack
      </Typography>
    </Box>
  );
}
