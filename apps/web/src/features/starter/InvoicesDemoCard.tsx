'use client';

import AddRounded from '@mui/icons-material/AddRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import Button from '@mui/material/Button';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import Typography from '@mui/material/Typography';
import {
  getErrorMessage,
  useClearSampleInvoices,
  useCreateSampleInvoice,
  useInvoices,
} from '@invoicetrack/api-client';
import { EmptyState, SectionCard, StatusChip, useToast } from '@invoicetrack/ui';
import { formatDate, formatMoney } from '@invoicetrack/utils';

export function InvoicesDemoCard() {
  const toast = useToast();
  const invoices = useInvoices(1, 8);
  const create = useCreateSampleInvoice();
  const clear = useClearSampleInvoices();

  const addSample = () =>
    create.mutate(undefined, {
      onSuccess: (invoice) => toast.success(`Sample invoice ${invoice.number} added`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const clearSamples = () =>
    clear.mutate(undefined, {
      onSuccess: ({ deleted }) =>
        toast.info(`Removed ${deleted} sample invoice${deleted === 1 ? '' : 's'}`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const items = invoices.data?.items ?? [];

  return (
    <SectionCard
      title="Invoices endpoint"
      subtitle="Sample rows from Postgres through GET /invoices"
      action={
        <Stack direction="row" spacing={1}>
          <Button
            size="small"
            variant="outlined"
            startIcon={<DeleteOutlineRounded />}
            onClick={clearSamples}
            disabled={clear.isPending || items.length === 0}
          >
            Clear
          </Button>
          <Button
            size="small"
            variant="contained"
            startIcon={<AddRounded />}
            onClick={addSample}
            disabled={create.isPending}
          >
            Add sample
          </Button>
        </Stack>
      }
    >
      {invoices.isPending && (
        <Stack spacing={1}>
          {[0, 1, 2].map((i) => (
            <Skeleton key={i} variant="rounded" height={40} />
          ))}
        </Stack>
      )}

      {invoices.isError && (
        <Typography color="error" variant="body2">
          {getErrorMessage(invoices.error, 'Could not load invoices')}
        </Typography>
      )}

      {invoices.isSuccess && items.length === 0 && (
        <EmptyState
          title="No invoices yet"
          description="Add a sample invoice to see a row come back from the database."
        />
      )}

      {items.length > 0 && (
        <TableContainer>
          <Table size="small">
            <TableHead>
              <TableRow>
                <TableCell>Number</TableCell>
                <TableCell>Client</TableCell>
                <TableCell>Due</TableCell>
                <TableCell>Status</TableCell>
                <TableCell align="right">Amount</TableCell>
              </TableRow>
            </TableHead>
            <TableBody>
              {items.map((invoice) => (
                <TableRow key={invoice.id} hover>
                  <TableCell sx={{ fontWeight: 600 }}>{invoice.number}</TableCell>
                  <TableCell>{invoice.clientName}</TableCell>
                  <TableCell>{formatDate(invoice.dueAt)}</TableCell>
                  <TableCell>
                    <StatusChip status={invoice.status} />
                  </TableCell>
                  <TableCell align="right" className="tabular">
                    {formatMoney(invoice.amount, invoice.currency)}
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </TableContainer>
      )}
    </SectionCard>
  );
}
