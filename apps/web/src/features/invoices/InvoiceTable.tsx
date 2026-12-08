'use client';

import { useRouter } from 'next/navigation';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import Typography from '@mui/material/Typography';
import type { Invoice } from '@invoicetrack/types';
import { StatusChip } from '@invoicetrack/ui';
import { formatDate, formatMoney } from '@invoicetrack/utils';
import { ROUTES } from '@/lib/routes';

export function InvoiceTable({
  invoices,
  hideClient,
}: {
  invoices: Invoice[];
  hideClient?: boolean;
}) {
  const router = useRouter();
  return (
    <TableContainer>
      <Table size="small">
        <TableHead>
          <TableRow>
            <TableCell>Number</TableCell>
            {!hideClient && <TableCell>Client</TableCell>}
            <TableCell sx={{ display: { xs: 'none', md: 'table-cell' } }}>Issued</TableCell>
            <TableCell>Due</TableCell>
            <TableCell>Status</TableCell>
            <TableCell align="right">Amount</TableCell>
            <TableCell align="right" sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
              Balance
            </TableCell>
          </TableRow>
        </TableHead>
        <TableBody>
          {invoices.map((invoice) => {
            const balance = Math.max(0, invoice.amount - invoice.amountPaid);
            return (
              <TableRow
                key={invoice.id}
                hover
                onClick={() => router.push(ROUTES.invoice(invoice.id))}
                sx={{ cursor: 'pointer' }}
              >
                <TableCell sx={{ fontWeight: 600 }}>{invoice.number}</TableCell>
                {!hideClient && <TableCell>{invoice.clientName}</TableCell>}
                <TableCell sx={{ display: { xs: 'none', md: 'table-cell' } }}>
                  {formatDate(invoice.issuedAt)}
                </TableCell>
                <TableCell>{formatDate(invoice.dueAt)}</TableCell>
                <TableCell>
                  <StatusChip status={invoice.status} />
                </TableCell>
                <TableCell align="right" className="tabular">
                  {formatMoney(invoice.amount, invoice.currency)}
                </TableCell>
                <TableCell
                  align="right"
                  className="tabular"
                  sx={{ display: { xs: 'none', sm: 'table-cell' } }}
                >
                  {balance > 0 && invoice.status !== 'VOID' && invoice.status !== 'DRAFT' ? (
                    formatMoney(balance, invoice.currency)
                  ) : (
                    <Typography component="span" variant="body2" color="text.disabled">
                      –
                    </Typography>
                  )}
                </TableCell>
              </TableRow>
            );
          })}
        </TableBody>
      </Table>
    </TableContainer>
  );
}
