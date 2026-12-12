'use client';

import { useEffect, useMemo, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import ArrowBackRounded from '@mui/icons-material/ArrowBackRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import Alert from '@mui/material/Alert';
import Autocomplete from '@mui/material/Autocomplete';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import IconButton from '@mui/material/IconButton';
import MenuItem from '@mui/material/MenuItem';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  useBusinessProfile,
  useClients,
  useCreateInvoice,
  useInvoice,
  useSendInvoice,
  useUpdateInvoice,
} from '@invoicetrack/api-client';
import type { Client, DiscountType, InvoiceDetail, InvoiceInput } from '@invoicetrack/types';
import { useToast } from '@invoicetrack/ui';
import {
  MAX_INVOICE_AMOUNT,
  bpsToPercent,
  calculateTotals,
  percentToBps,
} from '@invoicetrack/utils';
import { formatMoney } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { ClientDialog } from '@/features/clients/ClientDialog';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { addDays, fromInputDate, toInputDate } from '@/lib/dates';
import { CURRENCIES } from '@/lib/money';
import { ROUTES } from '@/lib/routes';

interface Line {
  key: number;
  description: string;
  quantity: string;
  unitPrice: number;
}

interface FormState {
  client: Pick<Client, 'id' | 'name' | 'email'> | null;
  issuedAt: string;
  dueAt: string;
  currency: string;
  lines: Line[];
  discountType: DiscountType;
  discountPercent: string;
  discountFixed: number;
  taxPercent: string;
  notes: string;
}

let nextKey = 1;
const blankLine = (): Line => ({ key: nextKey++, description: '', quantity: '1', unitPrice: 0 });

const toNumber = (text: string) => (text.trim() === '' ? NaN : Number(text));

function fromInvoice(invoice: InvoiceDetail): FormState {
  return {
    client: invoice.clientId
      ? { id: invoice.clientId, name: invoice.clientName, email: invoice.clientEmail }
      : null,
    issuedAt: toInputDate(invoice.issuedAt),
    dueAt: toInputDate(invoice.dueAt),
    currency: invoice.currency,
    lines: invoice.items.map((item) => ({
      key: nextKey++,
      description: item.description,
      quantity: String(item.quantity),
      unitPrice: item.unitPrice,
    })),
    discountType: invoice.discountType,
    discountPercent:
      invoice.discountType === 'PERCENT' ? String(bpsToPercent(invoice.discountValue)) : '',
    discountFixed: invoice.discountType === 'FIXED' ? invoice.discountValue : 0,
    taxPercent: invoice.taxBps ? String(bpsToPercent(invoice.taxBps)) : '',
    notes: invoice.notes ?? '',
  };
}

function Totals({ rows }: { rows: [string, string, boolean?][] }) {
  return (
    <Stack spacing={0.75} sx={{ ml: 'auto', width: { xs: '100%', sm: 320 } }}>
      {rows.map(([label, value, strong]) => (
        <Stack key={label} direction="row" justifyContent="space-between">
          <Typography
            color={strong ? 'text.primary' : 'text.secondary'}
            sx={{ fontWeight: strong ? 700 : 400 }}
          >
            {label}
          </Typography>
          <Typography
            className="tabular"
            sx={{ fontWeight: strong ? 700 : 500, fontSize: strong ? '1.125rem' : undefined }}
          >
            {value}
          </Typography>
        </Stack>
      ))}
    </Stack>
  );
}

// The same form writes a new invoice or edits a draft
function InvoiceForm({ invoice }: { invoice?: InvoiceDetail }) {
  const router = useRouter();
  const params = useSearchParams();
  const toast = useToast();
  const profile = useBusinessProfile();
  const clients = useClients({ pageSize: 100 });
  const create = useCreateInvoice();
  const update = useUpdateInvoice(invoice?.id ?? '');
  const send = useSendInvoice();
  const [addingClient, setAddingClient] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const defaults = profile.data;
  const [form, setForm] = useState<FormState>(() => {
    if (invoice) return fromInvoice(invoice);
    const today = new Date();
    return {
      client: null,
      issuedAt: toInputDate(today),
      dueAt: toInputDate(addDays(today, defaults?.defaultDueDays ?? 14)),
      currency: defaults?.currency ?? 'NGN',
      lines: [blankLine()],
      discountType: 'PERCENT',
      discountPercent: '',
      discountFixed: 0,
      taxPercent: defaults?.defaultTaxBps ? String(bpsToPercent(defaults.defaultTaxBps)) : '',
      notes: defaults?.defaultNotes ?? '',
    };
  });

  const wanted = params.get('client');
  const clientOptions = clients.data?.items ?? [];
  const selected =
    form.client ?? (!invoice ? (clientOptions.find((c) => c.id === wanted) ?? null) : null);
  const patch = (next: Partial<FormState>) => setForm((current) => ({ ...current, ...next }));
  const setLine = (key: number, next: Partial<Line>) =>
    setForm((current) => ({
      ...current,
      lines: current.lines.map((line) => (line.key === key ? { ...line, ...next } : line)),
    }));

  const discountValue =
    form.discountType === 'PERCENT'
      ? percentToBps(toNumber(form.discountPercent) || 0)
      : form.discountFixed;
  const taxBps = percentToBps(toNumber(form.taxPercent) || 0);

  const totals = useMemo(
    () =>
      calculateTotals(
        form.lines.map((line) => ({
          quantity: toNumber(line.quantity) || 0,
          unitPrice: line.unitPrice,
        })),
        form.discountType,
        discountValue,
        taxBps,
      ),
    [form.lines, form.discountType, discountValue, taxBps],
  );

  function build(): InvoiceInput | null {
    if (!selected) return fail('Choose a client for this invoice');
    if (form.lines.some((line) => !line.description.trim()))
      return fail('Every line needs a description');
    if (form.lines.some((line) => !(toNumber(line.quantity) > 0)))
      return fail('Every line needs a quantity above zero');
    if (form.dueAt < form.issuedAt) return fail('The due date cannot be before the issue date');
    if (form.discountType === 'PERCENT' && discountValue > 10_000)
      return fail('A discount cannot be more than 100%');
    if (taxBps > 10_000) return fail('Tax cannot be more than 100%');
    if (totals.total > MAX_INVOICE_AMOUNT)
      return fail('An invoice can be at most 20,000,000 in total');
    setError(null);
    return {
      clientId: selected.id,
      issuedAt: fromInputDate(form.issuedAt),
      dueAt: fromInputDate(form.dueAt),
      currency: form.currency,
      items: form.lines.map((line) => ({
        description: line.description.trim(),
        quantity: Number(line.quantity),
        unitPrice: line.unitPrice,
      })),
      discountType: form.discountType,
      discountValue,
      taxBps,
      notes: form.notes.trim() || undefined,
    };
  }

  function fail(message: string): null {
    setError(message);
    window.scrollTo({ top: 0, behavior: 'smooth' });
    return null;
  }

  function save(andSend: boolean) {
    const input = build();
    if (!input) return;
    const onError = (err: unknown) => fail(getErrorMessage(err));
    const done = (saved: InvoiceDetail) => {
      if (!andSend) {
        toast.success('Draft saved');
        return router.push(ROUTES.invoice(saved.id));
      }
      send.mutate(saved.id, {
        onSuccess: ({ delivered }) => {
          if (delivered) toast.success('Invoice sent');
          else toast.info('Marked as sent. Email is not set up, so share the link yourself.');
          router.push(ROUTES.invoice(saved.id));
        },
        onError: (err) => {
          const message = getErrorMessage(err);
          if (message) toast.error(`Saved as a draft, but it was not sent. ${message}`);
          router.push(ROUTES.invoice(saved.id));
        },
      });
    };
    if (invoice) update.mutate(input, { onSuccess: done, onError });
    else create.mutate(input, { onSuccess: done, onError });
  }

  const busy = create.isPending || update.isPending || send.isPending;
  const canSend = Boolean(selected?.email);

  return (
    <>
      <Button
        startIcon={<ArrowBackRounded />}
        onClick={() => router.push(invoice ? ROUTES.invoice(invoice.id) : ROUTES.invoices)}
        sx={{ justifySelf: 'start', ml: -1 }}
      >
        {invoice ? invoice.number : 'Invoices'}
      </Button>
      <PageHeader
        title={invoice ? `Edit ${invoice.number}` : 'New invoice'}
        subtitle={
          invoice
            ? 'Drafts can be changed until you send them.'
            : 'The number is added when you save.'
        }
      />

      {error && <Alert severity="error">{error}</Alert>}

      <Card>
        <CardHeader title="Client and dates" />
        <CardContent
          sx={{
            display: 'grid',
            gap: 2,
            gridTemplateColumns: { xs: '1fr', md: '1.4fr 1fr 1fr 0.7fr' },
          }}
        >
          <Autocomplete
            value={selected}
            options={clientOptions}
            loading={clients.isPending}
            getOptionLabel={(option) => option.name}
            isOptionEqualToValue={(a, b) => a.id === b.id}
            onChange={(_, value) => patch({ client: value })}
            noOptionsText="No clients yet"
            renderInput={(inputParams) => (
              <TextField
                {...inputParams}
                label="Client"
                required
                helperText={
                  selected && !selected.email ? (
                    'No email on file. You can still share the invoice link.'
                  ) : (
                    <Button
                      size="small"
                      onClick={() => setAddingClient(true)}
                      sx={{ p: 0, minWidth: 0 }}
                    >
                      Add a new client
                    </Button>
                  )
                }
              />
            )}
          />
          <TextField
            type="date"
            label="Issue date"
            value={form.issuedAt}
            onChange={(e) => patch({ issuedAt: e.target.value })}
            slotProps={{ inputLabel: { shrink: true } }}
          />
          <TextField
            type="date"
            label="Due date"
            value={form.dueAt}
            onChange={(e) => patch({ dueAt: e.target.value })}
            slotProps={{ inputLabel: { shrink: true } }}
          />
          <TextField
            select
            label="Currency"
            value={form.currency}
            onChange={(e) => patch({ currency: e.target.value })}
          >
            {CURRENCIES.map((code) => (
              <MenuItem key={code} value={code}>
                {code}
              </MenuItem>
            ))}
          </TextField>
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Items" />
        <CardContent sx={{ display: 'grid', gap: 2 }}>
          {form.lines.map((line, index) => (
            <Box
              key={line.key}
              sx={{
                display: 'grid',
                gap: 1.5,
                alignItems: 'start',
                gridTemplateColumns: { xs: '1fr 1fr', md: '2.6fr 0.7fr 1.2fr 1.1fr auto' },
              }}
            >
              <TextField
                label={index === 0 ? 'Description' : undefined}
                placeholder="What the work was"
                value={line.description}
                onChange={(e) => setLine(line.key, { description: e.target.value })}
                slotProps={{ htmlInput: { maxLength: 300, 'aria-label': 'Description' } }}
                sx={{ gridColumn: { xs: '1 / -1', md: 'auto' } }}
              />
              <TextField
                label={index === 0 ? 'Qty' : undefined}
                value={line.quantity}
                onChange={(e) => setLine(line.key, { quantity: e.target.value })}
                slotProps={{ htmlInput: { inputMode: 'decimal', 'aria-label': 'Quantity' } }}
              />
              <MoneyField
                label={index === 0 ? 'Unit price' : undefined}
                value={line.unitPrice}
                slotProps={{ htmlInput: { 'aria-label': 'Unit price' } }}
                currency={form.currency}
                onValueChange={(unitPrice) => setLine(line.key, { unitPrice })}
              />
              <Typography
                className="tabular"
                sx={{ pt: 1, fontWeight: 600, textAlign: { md: 'right' } }}
              >
                {formatMoney(
                  Math.round((toNumber(line.quantity) || 0) * line.unitPrice),
                  form.currency,
                )}
              </Typography>
              <IconButton
                aria-label="Remove line"
                disabled={form.lines.length === 1}
                onClick={() => patch({ lines: form.lines.filter((l) => l.key !== line.key) })}
              >
                <DeleteOutlineRounded fontSize="small" />
              </IconButton>
            </Box>
          ))}
          <Button
            startIcon={<AddRounded />}
            onClick={() => patch({ lines: [...form.lines, blankLine()] })}
            sx={{ justifySelf: 'start' }}
          >
            Add item
          </Button>
        </CardContent>
      </Card>

      <Box
        sx={{
          display: 'grid',
          gap: 3,
          gridTemplateColumns: { xs: '1fr', lg: '1fr 1fr' },
          alignItems: 'start',
        }}
      >
        <Card>
          <CardHeader title="Discount, tax and notes" />
          <CardContent sx={{ display: 'grid', gap: 2 }}>
            <Box
              sx={{
                display: 'grid',
                gap: 1.5,
                gridTemplateColumns: { xs: '1fr 1fr', sm: '1fr 1fr 1fr' },
              }}
            >
              <TextField
                select
                label="Discount"
                value={form.discountType}
                onChange={(e) => patch({ discountType: e.target.value as DiscountType })}
              >
                <MenuItem value="PERCENT">Percent</MenuItem>
                <MenuItem value="FIXED">Amount</MenuItem>
              </TextField>
              {form.discountType === 'PERCENT' ? (
                <TextField
                  label="Discount %"
                  value={form.discountPercent}
                  onChange={(e) => patch({ discountPercent: e.target.value })}
                  slotProps={{ htmlInput: { inputMode: 'decimal' } }}
                />
              ) : (
                <MoneyField
                  label="Discount"
                  value={form.discountFixed}
                  currency={form.currency}
                  onValueChange={(discountFixed) => patch({ discountFixed })}
                />
              )}
              <TextField
                label="Tax %"
                sx={{ gridColumn: { xs: '1 / -1', sm: 'auto' } }}
                value={form.taxPercent}
                onChange={(e) => patch({ taxPercent: e.target.value })}
                helperText="VAT is 7.5%"
                slotProps={{ htmlInput: { inputMode: 'decimal' } }}
              />
            </Box>
            <TextField
              label="Notes shown on the invoice"
              value={form.notes}
              onChange={(e) => patch({ notes: e.target.value })}
              multiline
              minRows={3}
              slotProps={{ htmlInput: { maxLength: 1000 } }}
            />
          </CardContent>
        </Card>

        <Card>
          <CardHeader title="Summary" />
          <CardContent>
            <Totals
              rows={[
                ['Subtotal', formatMoney(totals.subtotal, form.currency)],
                ...(totals.discountAmount > 0
                  ? ([['Discount', `-${formatMoney(totals.discountAmount, form.currency)}`]] as [
                      string,
                      string,
                    ][])
                  : []),
                ...(totals.taxAmount > 0
                  ? ([
                      [
                        `Tax (${bpsToPercent(taxBps)}%)`,
                        formatMoney(totals.taxAmount, form.currency),
                      ],
                    ] as [string, string][])
                  : []),
                ['Total', formatMoney(totals.total, form.currency), true],
              ]}
            />
          </CardContent>
        </Card>
      </Box>

      <Stack
        direction={{ xs: 'column-reverse', sm: 'row' }}
        spacing={1.5}
        sx={{ justifyContent: 'flex-end' }}
      >
        <Button onClick={() => router.back()} disabled={busy}>
          Cancel
        </Button>
        <Button variant="outlined" onClick={() => save(false)} disabled={busy}>
          {busy ? 'Saving...' : 'Save draft'}
        </Button>
        <Button
          variant="contained"
          onClick={() => save(true)}
          disabled={busy || !canSend}
          title={canSend ? undefined : 'Add an email to this client to send by email'}
        >
          Save and send
        </Button>
      </Stack>

      <ClientDialog
        open={addingClient}
        onClose={() => setAddingClient(false)}
        onSaved={(client) => patch({ client })}
      />
    </>
  );
}

export function NewInvoicePage() {
  const profile = useBusinessProfile();
  if (profile.isPending) return <Skeleton variant="rounded" height={420} />;
  return <InvoiceForm />;
}

export function EditInvoicePage({ id }: { id: string }) {
  const router = useRouter();
  const invoice = useInvoice(id);
  const locked = invoice.data !== undefined && invoice.data.status !== 'DRAFT';

  useEffect(() => {
    if (locked) router.replace(ROUTES.invoice(id));
  }, [locked, router, id]);

  if (invoice.isPending || locked) return <Skeleton variant="rounded" height={420} />;
  if (invoice.isError) {
    return (
      <QueryError
        message={getErrorMessage(invoice.error, 'Could not load this invoice')}
        onRetry={() => void invoice.refetch()}
      />
    );
  }
  return <InvoiceForm invoice={invoice.data} />;
}
