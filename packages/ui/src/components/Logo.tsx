'use client';

import Box from '@mui/material/Box';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';

export function LogoMark({ size = 30 }: { size?: number }) {
  return (
    <motion.span
      whileHover={{ scale: 1.05 }}
      whileTap={{ scale: 0.96 }}
      style={{ display: 'inline-flex', lineHeight: 0 }}
    >
      <svg width={size} height={size} viewBox="0 0 64 64" fill="none" aria-hidden="true">
        <rect width="64" height="64" rx="16" fill="var(--logo-tile)" />
        <rect x="18" y="16" width="7" height="32" rx="3.5" fill="var(--logo-letter)" />
        <rect x="18" y="16" width="28" height="7" rx="3.5" fill="var(--logo-letter)" />
        <rect x="18" y="28.5" width="20" height="7" rx="3.5" fill="var(--logo-accent)" />
        <rect x="18" y="41" width="28" height="7" rx="3.5" fill="var(--logo-letter)" />
      </svg>
    </motion.span>
  );
}

export function Logo({ size = 30, name = 'InvoiceTrack' }: { size?: number; name?: string }) {
  return (
    <Box
      component="span"
      sx={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: 1.25,
        px: 0.75,
        py: 0.25,
        borderRadius: 2,
        '&:hover': { backgroundColor: 'action.hover' },
      }}
    >
      <LogoMark size={size} />
      <Typography variant="h5" component="span" sx={{ lineHeight: 1 }}>
        {name}
      </Typography>
    </Box>
  );
}
