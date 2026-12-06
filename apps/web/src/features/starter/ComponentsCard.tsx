'use client';

import Stack from '@mui/material/Stack';
import Typography from '@mui/material/Typography';
import Button from '@mui/material/Button';
import TextField from '@mui/material/TextField';
import { INVOICE_STATUSES } from '@invoicetrack/types';
import { SectionCard, StatusChip, useToast } from '@invoicetrack/ui';

export function ComponentsCard() {
  const toast = useToast();

  return (
    <SectionCard
      title="Component library"
      subtitle="Styled once in the theme, flip the toggle above to compare modes"
    >
      <Stack spacing={3}>
        <Stack spacing={1}>
          <Typography variant="overline" color="text.secondary">
            Status chips
          </Typography>
          <Stack direction="row" spacing={1} useFlexGap sx={{ flexWrap: 'wrap' }}>
            {INVOICE_STATUSES.map((status) => (
              <StatusChip key={status} status={status} />
            ))}
          </Stack>
        </Stack>

        <Stack spacing={1}>
          <Typography variant="overline" color="text.secondary">
            Buttons
          </Typography>
          <Stack direction="row" spacing={1.5} useFlexGap sx={{ flexWrap: 'wrap' }}>
            <Button variant="contained">Primary</Button>
            <Button variant="outlined">Outlined</Button>
            <Button variant="text">Text</Button>
            <Button variant="contained" color="error">
              Delete
            </Button>
            <Button variant="contained" disabled>
              Disabled
            </Button>
          </Stack>
        </Stack>

        <Stack spacing={1}>
          <Typography variant="overline" color="text.secondary">
            Input
          </Typography>
          <TextField label="Client name" placeholder="Adaeze Studio" sx={{ maxWidth: 320 }} />
        </Stack>

        <Stack spacing={1}>
          <Typography variant="overline" color="text.secondary">
            Toast
          </Typography>
          <Stack direction="row" spacing={1.5} useFlexGap sx={{ flexWrap: 'wrap' }}>
            <Button variant="outlined" onClick={() => toast.success('Invoice saved')}>
              Success
            </Button>
            <Button variant="outlined" onClick={() => toast.error('Could not send the invoice')}>
              Error
            </Button>
            <Button variant="outlined" onClick={() => toast.info('Reminder scheduled')}>
              Info
            </Button>
          </Stack>
        </Stack>
      </Stack>
    </SectionCard>
  );
}
