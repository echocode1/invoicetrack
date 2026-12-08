'use client';

import { useState, type FormEvent } from 'react';
import Alert from '@mui/material/Alert';
import Button from '@mui/material/Button';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import MenuItem from '@mui/material/MenuItem';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useRecordPayment } from '@invoicetrack/api-client';
import type { RecordPaymentInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import { formatMoney } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { fromInputDate, toInputDate } from '@/lib/dates';

interface RecordPaymentDialogProps {
  open: boolean;
  invoiceId: string;
  number: string;
  currency: string;
  balance: number;
  onClose: () => void;
}

type Method = RecordPaymentInput['method'];

const methods: { value: Method; label: string }[] = [
  { value: 'TRANSFER', label: 'Bank transfer' },
  { value: 'CASH', label: 'Cash' },
  { value: 'OTHER', label: 'Other' },
];

export function RecordPaymentDialog({
  open,
  invoiceId,
  number,
  currency,
  balance,
  onClose,
}: RecordPaymentDialogProps) {
  const toast = useToast();
  const record = useRecordPayment(invoiceId);
  const [amount, setAmount] = useState(balance);
  const [method, setMethod] = useState<Method>('TRANSFER');
  const [error, setError] = useState<string | null>(null);

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const form = new FormData(event.currentTarget);
    if (amount <= 0) return setError('Enter the amount you received');
    if (amount > balance)
      return setError(`The most you can record is ${formatMoney(balance, currency)}`);
    setError(null);
    const date = String(form.get('date') ?? '');
    record.mutate(
      {
        amount,
        method,
        paidAt: date ? fromInputDate(date) : undefined,
        note: String(form.get('note') ?? '').trim() || undefined,
      },
      {
        onSuccess: () => {
          toast.success('Payment recorded');
          onClose();
        },
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Dialog open={open} onClose={record.isPending ? undefined : onClose} maxWidth="xs" fullWidth>
      <form onSubmit={submit}>
        <DialogTitle>Record a payment</DialogTitle>
        <DialogContent>
          <Stack spacing={2} sx={{ pt: 1 }}>
            <Typography variant="body2" color="text.secondary">
              {number} has {formatMoney(balance, currency)} left to pay.
            </Typography>
            {error && <Alert severity="error">{error}</Alert>}
            <MoneyField
              label="Amount received"
              value={amount}
              onValueChange={setAmount}
              currency={currency}
              autoFocus
              required
            />
            <TextField
              select
              label="Method"
              value={method}
              onChange={(e) => setMethod(e.target.value as Method)}
            >
              {methods.map((item) => (
                <MenuItem key={item.value} value={item.value}>
                  {item.label}
                </MenuItem>
              ))}
            </TextField>
            <TextField
              name="date"
              type="date"
              label="Date received"
              defaultValue={toInputDate(new Date())}
              slotProps={{ inputLabel: { shrink: true } }}
            />
            <TextField
              name="note"
              label="Note (optional)"
              slotProps={{ htmlInput: { maxLength: 300 } }}
            />
          </Stack>
        </DialogContent>
        <DialogActions sx={{ px: 3, pb: 2 }}>
          <Button onClick={onClose} disabled={record.isPending}>
            Cancel
          </Button>
          <Button type="submit" variant="contained" disabled={record.isPending}>
            {record.isPending ? 'Saving...' : 'Record payment'}
          </Button>
        </DialogActions>
      </form>
    </Dialog>
  );
}
