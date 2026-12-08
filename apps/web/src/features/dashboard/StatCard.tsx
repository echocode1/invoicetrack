'use client';

import type { ReactNode } from 'react';
import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import { tint, vars } from '@invoicetrack/ui';

export interface StatCardProps {
  label: string;
  value: string;
  hint: string;
  icon?: ReactNode;
  tone?: 'primary' | 'error' | 'success' | 'info';
  index?: number;
}

export function StatCard({ label, value, hint, icon, tone = 'primary', index = 0 }: StatCardProps) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 14 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.45, delay: index * 0.07, ease: [0.22, 1, 0.36, 1] }}
    >
      <Card sx={{ height: '100%' }}>
        <CardContent
          sx={{
            display: 'flex',
            gap: 2,
            alignItems: 'flex-start',
            justifyContent: 'space-between',
          }}
        >
          <Box sx={{ minWidth: 0 }}>
            <Typography variant="body2" color="text.secondary">
              {label}
            </Typography>
            <Typography
              variant="h3"
              component="p"
              className="tabular"
              noWrap
              sx={{ mt: 0.75, fontSize: { xs: '1.25rem', sm: '1.5rem' } }}
            >
              {value}
            </Typography>
            <Typography variant="caption" color="text.secondary">
              {hint}
            </Typography>
          </Box>
          {icon && (
            <Box
              sx={(theme) => ({
                flexShrink: 0,
                display: { xs: 'none', sm: 'grid' },
                placeItems: 'center',
                width: 40,
                height: 40,
                borderRadius: 2.5,
                color: `${tone}.main`,
                bgcolor: tint(vars(theme).palette[tone].main, 13),
              })}
            >
              {icon}
            </Box>
          )}
        </CardContent>
      </Card>
    </motion.div>
  );
}
