'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import { getErrorMessage, useCreateClient, useUpdateClient } from '@invoicetrack/api-client';
import type { Client } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';

interface ClientDialogProps {
  open: boolean;
  client?: Client;
  onClose: () => void;
  onSaved?: (client: Client) => void;
}

export function ClientDialog({ open, client, onClose, onSaved }: ClientDialogProps) {
  const toast = useToast();
  const create = useCreateClient();
  const update = useUpdateClient(client?.id ?? '');
  const [error, setError] = useState<string | null>(null);
  const busy = create.isPending || update.isPending;

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    const field = (name: string) => String(form.get(name) ?? '').trim();
    const input = {
      name: field('name'),
      email: field('email'),
      phone: field('phone'),
      address: field('address'),
      notes: field('notes'),
    };
    setError(null);
    const done = (saved: Client) => {
      toast.success(client ? 'Client updated' : 'Client added');
      onSaved?.(saved);
      onClose();
    };
    const fail = (err: unknown) => setError(getErrorMessage(err));
    if (client) update.mutate(input, { onSuccess: done, onError: fail });
    else create.mutate(input, { onSuccess: done, onError: fail });
  }

  return (
    <Dialog open={open} onClose={busy ? undefined : onClose} maxWidth="sm" fullWidth>
      <form onSubmit={submit}>
        <DialogTitle>{client ? 'Edit client' : 'New client'}</DialogTitle>
        <DialogContent>
          <Stack spacing={2} sx={{ pt: 1 }}>
            {error && <Alert severity="error">{error}</Alert>}
            <TextField
              name="name"
              label="Name"
              defaultValue={client?.name}
              required
              autoFocus
              slotProps={{ htmlInput: { maxLength: 120 } }}
            />
            <TextField
              name="email"
              type="email"
              label="Email"
              defaultValue={client?.email ?? ''}
              helperText="Needed to email invoices and reminders"
            />
            <TextField name="phone" label="Phone" defaultValue={client?.phone ?? ''} />
            <TextField
              name="address"
              label="Address"
              defaultValue={client?.address ?? ''}
              multiline
              minRows={2}
            />
            <TextField
              name="notes"
              label="Private notes"
              defaultValue={client?.notes ?? ''}
              multiline
              minRows={2}
              helperText="Only you can see these"
            />
          </Stack>
        </DialogContent>
        <DialogActions sx={{ px: 3, pb: 2 }}>
          <Button onClick={onClose} disabled={busy}>
            Cancel
          </Button>
          <Button type="submit" variant="contained" disabled={busy}>
            {busy ? 'Saving...' : 'Save client'}
          </Button>
        </DialogActions>
      </form>
    </Dialog>
  );
}
