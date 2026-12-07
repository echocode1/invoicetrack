'use client';

import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import { INVOICE_STATUSES, type InvoiceStatus } from '@invoicetrack/types';
import { titleCase } from '@invoicetrack/utils';

const colors: Record<InvoiceStatus, string> = {
  DRAFT: 'text.disabled',
  SENT: 'info.main',
  PARTIALLY_PAID: 'warning.main',
  PAID: 'success.main',
  OVERDUE: 'error.main',
  VOID: 'divider',
};

export function StatusBreakdown({ counts }: { counts: Record<InvoiceStatus, number> }) {
  const total = INVOICE_STATUSES.reduce((sum, status) => sum + counts[status], 0);

  return (
    <Card sx={{ height: '100%' }}>
      <CardHeader
        title="By status"
        subheader={`${total} invoice${total === 1 ? '' : 's'} in total`}
      />
      <CardContent>
        <Stack spacing={1.75}>
          {INVOICE_STATUSES.map((status, i) => (
            <Box key={status}>
              <Stack direction="row" sx={{ justifyContent: 'space-between', mb: 0.5 }}>
                <Typography variant="body2">{titleCase(status)}</Typography>
                <Typography variant="body2" className="tabular" sx={{ fontWeight: 650 }}>
                  {counts[status]}
                </Typography>
              </Stack>
              <Box sx={{ height: 6, borderRadius: 3, bgcolor: 'action.hover', overflow: 'hidden' }}>
                <Box
                  component={motion.div}
                  initial={{ width: 0 }}
                  animate={{ width: total ? `${(counts[status] / total) * 100}%` : 0 }}
                  transition={{ duration: 0.7, delay: 0.2 + i * 0.05, ease: [0.22, 1, 0.36, 1] }}
                  sx={{ height: '100%', borderRadius: 3, bgcolor: colors[status] }}
                />
              </Box>
            </Box>
          ))}
        </Stack>
      </CardContent>
    </Card>
  );
}
