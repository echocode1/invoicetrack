'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import Autocomplete from '@mui/material/Autocomplete';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import Chip from '@mui/material/Chip';
import Dialog from '@mui/material/Dialog';
import DialogActions from '@mui/material/DialogActions';
import DialogContent from '@mui/material/DialogContent';
import DialogTitle from '@mui/material/DialogTitle';
import Skeleton from '@mui/material/Skeleton';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import ToggleButton from '@mui/material/ToggleButton';
import ToggleButtonGroup from '@mui/material/ToggleButtonGroup';
import {
  getErrorMessage,
  paymentsService,
  useInvoices,
  usePaymentSummary,
  usePayments,
} from '@invoicetrack/api-client';
import type { Invoice, PaymentMethod } from '@invoicetrack/types';
import { EmptyState } from '@invoicetrack/ui';
import { formatDate, formatMoney, formatMoneyWhole, titleCase } from '@invoicetrack/utils';
import { ExportButton } from '@/components/ExportButton';
import { Pager } from '@/components/Pager';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { StatCard } from '@/features/dashboard/StatCard';
import { RecordPaymentDialog } from '@/features/invoices/RecordPaymentDialog';
import { ROUTES } from '@/lib/routes';

const PAGE_SIZE = 12;
const OPEN = ['SENT', 'PARTIALLY_PAID', 'OVERDUE', 'DRAFT'];

function PickInvoice({
  onPick,
  onClose,
}: {
  onPick: (invoice: Invoice) => void;
  onClose: () => void;
}) {
  const invoices = useInvoices({ pageSize: 50 });
  const options = (invoices.data?.items ?? []).filter(
    (invoice) => OPEN.includes(invoice.status) && invoice.amount > invoice.amountPaid,
  );
  const [chosen, setChosen] = useState<Invoice | null>(null);

  return (
    <Dialog open onClose={onClose} maxWidth="xs" fullWidth>
      <DialogTitle>Which invoice was paid?</DialogTitle>
      <DialogContent>
        <Autocomplete
          sx={{ pt: 1 }}
          options={options}
          loading={invoices.isPending}
          value={chosen}
          onChange={(_, value) => setChosen(value)}
          getOptionLabel={(invoice) => `${invoice.number}, ${invoice.clientName}`}
          noOptionsText="No unpaid invoices"
          renderInput={(params) => <TextField {...params} label="Invoice" autoFocus />}
        />
      </DialogContent>
      <DialogActions sx={{ px: 3, pb: 2 }}>
        <Button onClick={onClose}>Cancel</Button>
        <Button variant="contained" disabled={!chosen} onClick={() => chosen && onPick(chosen)}>
          Continue
        </Button>
      </DialogActions>
    </Dialog>
  );
}

export function PaymentsPage() {
  const router = useRouter();
  const [method, setMethod] = useState<PaymentMethod | 'ALL'>('ALL');
  const [page, setPage] = useState(1);
  const [picking, setPicking] = useState(false);
  const [target, setTarget] = useState<Invoice | null>(null);
  const summary = usePaymentSummary();
  const payments = usePayments({
    page,
    pageSize: PAGE_SIZE,
    method: method === 'ALL' ? undefined : method,
  });
  const data = payments.data;
  const nothingYet = data && data.total === 0 && method === 'ALL';

  return (
    <>
      <PageHeader
        title="Payments"
        subtitle="Every payment you have received, online or by hand."
        action={
          <>
            <ExportButton
              name="payments"
              load={() => paymentsService.exportCsv(method === 'ALL' ? undefined : method)}
            />
            <Button variant="contained" startIcon={<AddRounded />} onClick={() => setPicking(true)}>
              Record payment
            </Button>
          </>
        }
      />

      {summary.data && (
        <Box
          sx={{
            display: 'grid',
            gap: 2,
            gridTemplateColumns: {
              xs: 'repeat(2, minmax(0, 1fr))',
              lg: 'repeat(4, minmax(0, 1fr))',
            },
          }}
        >
          <StatCard
            index={0}
            tone="success"
            label="This month"
            value={formatMoneyWhole(summary.data.thisMonth)}
            hint="Received so far"
          />
          <StatCard
            index={1}
            label="All time"
            value={formatMoneyWhole(summary.data.allTime)}
            hint={`${summary.data.count} payments`}
          />
          <StatCard
            index={2}
            tone="info"
            label="Via Paystack"
            value={formatMoneyWhole(summary.data.byMethod.PAYSTACK)}
            hint="Paid online"
          />
          <StatCard
            index={3}
            label="By hand"
            value={formatMoneyWhole(
              summary.data.byMethod.TRANSFER +
                summary.data.byMethod.CASH +
                summary.data.byMethod.OTHER,
            )}
            hint="Transfers and cash"
          />
        </Box>
      )}

      {payments.isError && (
        <QueryError
          message={getErrorMessage(payments.error)}
          onRetry={() => void payments.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No payments yet"
            description="Payments show up here when a client pays online or when you record one by hand."
          />
        </Card>
      ) : (
        <Card>
          <Box sx={{ p: 2 }}>
            <ToggleButtonGroup
              exclusive
              size="small"
              value={method}
              aria-label="Filter by method"
              onChange={(_, value: PaymentMethod | 'ALL' | null) => {
                if (value) {
                  setMethod(value);
                  setPage(1);
                }
              }}
            >
              {(['ALL', 'PAYSTACK', 'TRANSFER', 'CASH', 'OTHER'] as const).map((value) => (
                <ToggleButton key={value} value={value} sx={{ px: 1.75 }}>
                  {value === 'ALL' ? 'All' : titleCase(value)}
                </ToggleButton>
              ))}
            </ToggleButtonGroup>
          </Box>
          {payments.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={240} />
            </Box>
          ) : (
            <TableContainer>
              <Table size="small">
                <TableHead>
                  <TableRow>
                    <TableCell>Date</TableCell>
                    <TableCell>Invoice</TableCell>
                    <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>Client</TableCell>
                    <TableCell>Method</TableCell>
                    <TableCell align="right">Amount</TableCell>
                  </TableRow>
                </TableHead>
                <TableBody>
                  {data?.items.map((payment) => (
                    <TableRow
                      key={payment.id}
                      hover
                      onClick={() => router.push(ROUTES.invoice(payment.invoiceId))}
                      sx={{ cursor: 'pointer' }}
                    >
                      <TableCell>{formatDate(payment.paidAt)}</TableCell>
                      <TableCell sx={{ fontWeight: 600 }}>{payment.invoiceNumber}</TableCell>
                      <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
                        {payment.clientName}
                      </TableCell>
                      <TableCell>
                        <Chip
                          size="small"
                          label={titleCase(payment.method)}
                          variant={payment.method === 'PAYSTACK' ? 'filled' : 'outlined'}
                        />
                      </TableCell>
                      <TableCell align="right" className="tabular" sx={{ fontWeight: 600 }}>
                        {formatMoney(payment.amount, payment.currency)}
                      </TableCell>
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </TableContainer>
          )}
          {data && <Pager total={data.total} page={page} pageSize={PAGE_SIZE} onPage={setPage} />}
        </Card>
      )}

      {picking && (
        <PickInvoice
          onClose={() => setPicking(false)}
          onPick={(invoice) => {
            setPicking(false);
            setTarget(invoice);
          }}
        />
      )}
      {target && (
        <RecordPaymentDialog
          open
          invoiceId={target.id}
          number={target.number}
          currency={target.currency}
          balance={target.amount - target.amountPaid}
          onClose={() => setTarget(null)}
        />
      )}
    </>
  );
}
