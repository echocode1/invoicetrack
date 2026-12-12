'use client';

import { useEffect, useRef, useState, type FormEvent } from 'react';
import { useSearchParams } from 'next/navigation';
import CheckCircleRounded from '@mui/icons-material/CheckCircleRounded';
import DownloadRounded from '@mui/icons-material/DownloadRounded';
import LockOutlined from '@mui/icons-material/LockOutlined';
import Alert from '@mui/material/Alert';
import Avatar from '@mui/material/Avatar';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import CircularProgress from '@mui/material/CircularProgress';
import Container from '@mui/material/Container';
import Paper from '@mui/material/Paper';
import Stack from '@mui/material/Stack';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  publicService,
  usePayInvoice,
  usePublicInvoice,
  useVerifyPayment,
} from '@invoicetrack/api-client';
import type { PublicInvoice } from '@invoicetrack/types';
import { Logo, StatusChip, ThemeModeToggle } from '@invoicetrack/ui';
import { bpsToPercent, formatDate, formatMoney, titleCase } from '@invoicetrack/utils';
import { MoneyField } from '@/components/MoneyField';
import { site } from '@/lib/site';

function Row({ label, value, strong }: { label: string; value: string; strong?: boolean }) {
  return (
    <Stack direction="row" justifyContent="space-between">
      <Typography
        color={strong ? 'text.primary' : 'text.secondary'}
        sx={{ fontWeight: strong ? 700 : 400 }}
      >
        {label}
      </Typography>
      <Typography className="tabular" sx={{ fontWeight: strong ? 700 : 500 }}>
        {value}
      </Typography>
    </Stack>
  );
}

function PayPanel({ token, invoice }: { token: string; invoice: PublicInvoice }) {
  const pay = usePayInvoice(token);
  const [amount, setAmount] = useState(invoice.balance);
  const [error, setError] = useState<string | null>(null);
  const money = (value: number) => formatMoney(value, invoice.currency);

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const email = String(new FormData(event.currentTarget).get('email') ?? '').trim();
    if (amount <= 0 || amount > invoice.balance)
      return setError(`Enter an amount up to ${money(invoice.balance)}`);
    setError(null);
    pay.mutate(
      { email, amount },
      {
        onSuccess: ({ authorizationUrl }) => window.location.assign(authorizationUrl),
        onError: (err) => setError(getErrorMessage(err)),
      },
    );
  }

  return (
    <Paper
      variant="sheet"
      component="form"
      onSubmit={submit}
      sx={{ p: 3, display: 'grid', gap: 2 }}
    >
      <Box>
        <Typography variant="h5">Pay this invoice</Typography>
        <Typography variant="body2" color="text.secondary">
          Pay all of it, or part now and the rest later.
        </Typography>
      </Box>
      {error && <Alert severity="error">{error}</Alert>}
      <TextField
        name="email"
        type="email"
        label="Your email"
        helperText="Paystack sends your receipt here"
        required
      />
      <MoneyField
        label="Amount"
        value={amount}
        onValueChange={setAmount}
        currency={invoice.currency}
        required
      />
      <Button type="submit" variant="contained" size="large" disabled={pay.isPending}>
        {pay.isPending ? 'Opening Paystack...' : `Pay ${money(amount)}`}
      </Button>
      <Stack direction="row" spacing={0.75} alignItems="center" justifyContent="center">
        <LockOutlined sx={{ fontSize: 14, color: 'text.secondary' }} />
        <Typography variant="caption" color="text.secondary">
          Secure checkout by Paystack
        </Typography>
      </Stack>
    </Paper>
  );
}

export function PublicInvoicePage({ token }: { token: string }) {
  const params = useSearchParams();
  const reference = params.get('reference') ?? params.get('trxref');
  const query = usePublicInvoice(token);
  const verify = useVerifyPayment(token);
  const checked = useRef<string | null>(null);

  // Paystack sends the client back here with the payment reference
  useEffect(() => {
    if (reference && checked.current !== reference) {
      checked.current = reference;
      verify.mutate(reference);
    }
  }, [reference, verify]);

  const invoice = query.data;
  const money = (value: number) => formatMoney(value, invoice?.currency);

  return (
    <Box sx={{ minHeight: '100dvh', bgcolor: 'background.default' }}>
      <Container maxWidth="md" sx={{ py: 3 }}>
        <Stack direction="row" justifyContent="space-between" alignItems="center" sx={{ mb: 3 }}>
          <Logo name={site.name} />
          <ThemeModeToggle />
        </Stack>

        {query.isPending && (
          <Stack alignItems="center" spacing={2} sx={{ py: 10 }}>
            <CircularProgress aria-label="Loading invoice" />
            <Typography color="text.secondary" variant="body2">
              Loading the invoice. The first load can take a few seconds.
            </Typography>
          </Stack>
        )}

        {query.isError && getErrorMessage(query.error, 'This invoice link is not valid.') && (
          <Alert severity="error">
            {getErrorMessage(query.error, 'This invoice link is not valid.')}
          </Alert>
        )}

        {invoice && (
          <Box sx={{ display: 'grid', gap: 3 }}>
            {verify.isPending && (
              <Alert severity="info">Confirming your payment with Paystack...</Alert>
            )}
            {verify.isSuccess && (
              <Alert severity="success" icon={<CheckCircleRounded />}>
                Payment received. Thank you.
              </Alert>
            )}
            {verify.isError && getErrorMessage(verify.error) && (
              <Alert severity="error">{getErrorMessage(verify.error)}</Alert>
            )}

            <Box
              sx={{
                display: 'grid',
                gap: 3,
                gridTemplateColumns: {
                  xs: 'minmax(0, 1fr)',
                  md: 'minmax(0, 1.6fr) minmax(0, 1fr)',
                },
                alignItems: 'start',
              }}
            >
              <Paper variant="sheet" sx={{ p: { xs: 2.5, sm: 4 }, display: 'grid', gap: 3 }}>
                <Stack
                  direction="row"
                  justifyContent="space-between"
                  alignItems="flex-start"
                  gap={2}
                >
                  <Stack direction="row" spacing={1.5} alignItems="center" sx={{ minWidth: 0 }}>
                    {invoice.business.logo && (
                      <Avatar
                        variant="rounded"
                        src={invoice.business.logo}
                        sx={{ width: 48, height: 48 }}
                      />
                    )}
                    <Box sx={{ minWidth: 0 }}>
                      <Typography variant="h5" noWrap>
                        {invoice.business.name || 'Invoice'}
                      </Typography>
                      <Typography
                        variant="body2"
                        color="text.secondary"
                        sx={{ whiteSpace: 'pre-line' }}
                      >
                        {[invoice.business.address, invoice.business.email, invoice.business.phone]
                          .filter(Boolean)
                          .join('\n')}
                      </Typography>
                    </Box>
                  </Stack>
                  <Box sx={{ textAlign: 'right' }}>
                    <Typography variant="overline" color="text.secondary">
                      Invoice
                    </Typography>
                    <Typography variant="h4">{invoice.number}</Typography>
                    <StatusChip status={invoice.status} />
                  </Box>
                </Stack>

                <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: 'repeat(3, 1fr)' }}>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Billed to
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{invoice.clientName}</Typography>
                  </Box>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Issued
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{formatDate(invoice.issuedAt)}</Typography>
                  </Box>
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Due
                    </Typography>
                    <Typography sx={{ fontWeight: 600 }}>{formatDate(invoice.dueAt)}</Typography>
                  </Box>
                </Box>

                <TableContainer>
                  <Table size="small">
                    <TableHead>
                      <TableRow>
                        <TableCell>Description</TableCell>
                        <TableCell align="right">Qty</TableCell>
                        <TableCell align="right">Amount</TableCell>
                      </TableRow>
                    </TableHead>
                    <TableBody>
                      {invoice.items.map((item) => (
                        <TableRow key={item.id}>
                          <TableCell>{item.description}</TableCell>
                          <TableCell align="right">{item.quantity}</TableCell>
                          <TableCell align="right" className="tabular">
                            {money(item.amount)}
                          </TableCell>
                        </TableRow>
                      ))}
                    </TableBody>
                  </Table>
                </TableContainer>

                <Stack spacing={0.75} sx={{ ml: 'auto', width: { xs: '100%', sm: 300 } }}>
                  <Row label="Subtotal" value={money(invoice.subtotal)} />
                  {invoice.discountAmount > 0 && (
                    <Row label="Discount" value={`-${money(invoice.discountAmount)}`} />
                  )}
                  {invoice.taxAmount > 0 && (
                    <Row
                      label={`Tax (${bpsToPercent(invoice.taxBps)}%)`}
                      value={money(invoice.taxAmount)}
                    />
                  )}
                  <Row label="Total" value={money(invoice.amount)} strong />
                  {invoice.amountPaid > 0 && (
                    <Row label="Paid" value={`-${money(invoice.amountPaid)}`} />
                  )}
                  <Row label="Balance due" value={money(invoice.balance)} strong />
                </Stack>

                {invoice.payments.length > 0 && (
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Payments received
                    </Typography>
                    {invoice.payments.map((payment, index) => (
                      <Typography key={index} variant="body2">
                        {formatDate(payment.paidAt)}, {titleCase(payment.method)},{' '}
                        {money(payment.amount)}
                      </Typography>
                    ))}
                  </Box>
                )}

                {invoice.notes && (
                  <Box>
                    <Typography variant="caption" color="text.secondary">
                      Notes
                    </Typography>
                    <Typography variant="body2" sx={{ whiteSpace: 'pre-line' }}>
                      {invoice.notes}
                    </Typography>
                  </Box>
                )}

                <Button
                  component="a"
                  href={publicService.pdfUrl(token)}
                  variant="outlined"
                  startIcon={<DownloadRounded />}
                  sx={{ justifySelf: 'start' }}
                >
                  Download PDF
                </Button>
              </Paper>

              <Stack spacing={2}>
                {invoice.canPay ? (
                  <PayPanel key={invoice.amountPaid} token={token} invoice={invoice} />
                ) : (
                  <Paper variant="panel" sx={{ p: 3 }}>
                    <Typography variant="h5">
                      {invoice.status === 'PAID'
                        ? 'This invoice is paid'
                        : invoice.status === 'VOID'
                          ? 'This invoice was cancelled'
                          : 'Pay by transfer'}
                    </Typography>
                    <Typography
                      variant="body2"
                      color="text.secondary"
                      sx={{ mt: 0.75, whiteSpace: 'pre-line' }}
                    >
                      {invoice.status === 'PAID'
                        ? 'Nothing more is due. Thank you.'
                        : invoice.status === 'VOID'
                          ? 'There is nothing to pay.'
                          : (invoice.business.bankDetails ??
                            'Online payment is not available for this invoice. Contact the sender to pay.')}
                    </Typography>
                  </Paper>
                )}
                {invoice.canPay && invoice.business.bankDetails && (
                  <Paper variant="panel" sx={{ p: 2.5 }}>
                    <Typography variant="subtitle2">Prefer a bank transfer?</Typography>
                    <Typography
                      variant="body2"
                      color="text.secondary"
                      sx={{ mt: 0.5, whiteSpace: 'pre-line' }}
                    >
                      {invoice.business.bankDetails}
                    </Typography>
                  </Paper>
                )}
              </Stack>
            </Box>
          </Box>
        )}

        <Typography
          variant="caption"
          color="text.secondary"
          sx={{ display: 'block', textAlign: 'center', mt: 5 }}
        >
          Sent with {site.name}
        </Typography>
      </Container>
    </Box>
  );
}
