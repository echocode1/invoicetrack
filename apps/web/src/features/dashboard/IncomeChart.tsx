'use client';

import Box from '@mui/material/Box';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import type { MonthlyIncome } from '@invoicetrack/types';
import { tint, vars } from '@invoicetrack/ui';

const thousands = (amount: number) => Math.round(amount / 100 / 1000);

export function IncomeChart({ months }: { months: MonthlyIncome[] }) {
  const peak = Math.max(1, ...months.map((m) => m.amount));
  const total = months.reduce((sum, m) => sum + m.amount, 0);

  return (
    <Card sx={{ height: '100%' }}>
      <CardHeader title="Income by month" subheader="Paid invoices, in thousands of naira" />
      <CardContent>
        {total === 0 ? (
          <Typography color="text.secondary" variant="body2" sx={{ py: 6, textAlign: 'center' }}>
            Paid invoices will show up here.
          </Typography>
        ) : (
          <Box sx={{ display: 'flex', alignItems: 'flex-end', gap: { xs: 1, sm: 2 }, height: 190 }}>
            {months.map((month, i) => {
              const last = i === months.length - 1;
              return (
                <Box
                  key={month.month}
                  sx={{
                    flex: 1,
                    height: '100%',
                    display: 'flex',
                    flexDirection: 'column',
                    justifyContent: 'flex-end',
                    gap: 0.75,
                  }}
                >
                  <Typography
                    variant="caption"
                    color="text.secondary"
                    className="tabular"
                    sx={{ textAlign: 'center' }}
                  >
                    {month.amount ? thousands(month.amount) : '–'}
                  </Typography>
                  <Box
                    component={motion.div}
                    initial={{ scaleY: 0 }}
                    animate={{ scaleY: 1 }}
                    transition={{ duration: 0.7, delay: 0.15 + i * 0.06, ease: [0.22, 1, 0.36, 1] }}
                    sx={(theme) => ({
                      height: `${(month.amount / peak) * 78}%`,
                      minHeight: 6,
                      transformOrigin: 'bottom',
                      borderRadius: '8px 8px 4px 4px',
                      bgcolor: last ? 'primary.main' : tint(vars(theme).palette.primary.main, 28),
                    })}
                  />
                  <Typography variant="caption" color="text.secondary" sx={{ textAlign: 'center' }}>
                    {month.label}
                  </Typography>
                </Box>
              );
            })}
          </Box>
        )}
      </CardContent>
    </Card>
  );
}
