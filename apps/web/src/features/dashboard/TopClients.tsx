'use client';

import Link from 'next/link';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import { motion } from 'framer-motion';
import type { TopClient } from '@invoicetrack/types';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ROUTES } from '@/lib/routes';

export function TopClients({ clients }: { clients: TopClient[] }) {
  if (clients.length === 0) return null;
  const peak = Math.max(...clients.map((c) => c.paid));

  return (
    <Card>
      <CardHeader
        title="Top clients"
        subheader="By money received"
        action={
          <Button component={Link} href={ROUTES.clients} size="small" variant="outlined">
            All clients
          </Button>
        }
      />
      <CardContent sx={{ display: 'grid', gap: 2 }}>
        {clients.map((client, i) => (
          <Box key={client.name}>
            <Stack direction="row" justifyContent="space-between" sx={{ mb: 0.5 }}>
              <Typography variant="body2" sx={{ fontWeight: 600 }}>
                {client.name}
              </Typography>
              <Typography variant="body2" className="tabular" color="text.secondary">
                {formatMoneyWhole(client.paid)}
              </Typography>
            </Stack>
            <Box sx={{ height: 6, borderRadius: 99, bgcolor: 'action.hover', overflow: 'hidden' }}>
              <Box
                component={motion.div}
                initial={{ scaleX: 0 }}
                animate={{ scaleX: 1 }}
                transition={{ duration: 0.7, delay: 0.1 + i * 0.08, ease: [0.22, 1, 0.36, 1] }}
                sx={{
                  height: '100%',
                  width: `${(client.paid / peak) * 100}%`,
                  transformOrigin: 'left',
                  bgcolor: 'primary.main',
                  borderRadius: 99,
                }}
              />
            </Box>
          </Box>
        ))}
      </CardContent>
    </Card>
  );
}
