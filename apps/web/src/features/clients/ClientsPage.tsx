'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import SearchRounded from '@mui/icons-material/SearchRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import InputAdornment from '@mui/material/InputAdornment';
import Skeleton from '@mui/material/Skeleton';
import Table from '@mui/material/Table';
import TableBody from '@mui/material/TableBody';
import TableCell from '@mui/material/TableCell';
import TableContainer from '@mui/material/TableContainer';
import TableHead from '@mui/material/TableHead';
import TableRow from '@mui/material/TableRow';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useClients } from '@invoicetrack/api-client';
import { EmptyState } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { Pager } from '@/components/Pager';
import { useDebounced } from '@/components/useDebounced';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { ClientDialog } from './ClientDialog';

const PAGE_SIZE = 15;

export function ClientsPage() {
  const router = useRouter();
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [adding, setAdding] = useState(false);
  const term = useDebounced(search.trim());
  const clients = useClients({ page, pageSize: PAGE_SIZE, search: term || undefined });
  const data = clients.data;
  const nothingYet = data && data.total === 0 && !term;

  return (
    <>
      <PageHeader
        title="Clients"
        subtitle="Everyone you bill, and what each of them owes."
        action={
          <Button variant="contained" startIcon={<AddRounded />} onClick={() => setAdding(true)}>
            New client
          </Button>
        }
      />

      {clients.isError && (
        <QueryError
          message={getErrorMessage(clients.error)}
          onRetry={() => void clients.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No clients yet"
            description="Add the people you invoice. Their details fill in every invoice you write."
            action={
              <Button variant="contained" onClick={() => setAdding(true)}>
                Add your first client
              </Button>
            }
          />
        </Card>
      ) : (
        <Card>
          <Box sx={{ p: 2 }}>
            <TextField
              fullWidth
              placeholder="Search by name or email"
              value={search}
              onChange={(event) => {
                setSearch(event.target.value);
                setPage(1);
              }}
              slotProps={{
                input: {
                  startAdornment: (
                    <InputAdornment position="start">
                      <SearchRounded fontSize="small" />
                    </InputAdornment>
                  ),
                },
              }}
              sx={{ maxWidth: 360 }}
            />
          </Box>
          {clients.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={220} />
            </Box>
          ) : data && data.items.length === 0 ? (
            <Typography color="text.secondary" sx={{ p: 3, textAlign: 'center' }}>
              No clients match that search.
            </Typography>
          ) : (
            <TableContainer>
              <Table>
                <TableHead>
                  <TableRow>
                    <TableCell>Client</TableCell>
                    <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>Email</TableCell>
                    <TableCell align="right">Invoices</TableCell>
                    <TableCell align="right" sx={{ display: { xs: 'none', md: 'table-cell' } }}>
                      Paid
                    </TableCell>
                    <TableCell align="right">Owes</TableCell>
                  </TableRow>
                </TableHead>
                <TableBody>
                  {data?.items.map((client) => (
                    <TableRow
                      key={client.id}
                      hover
                      onClick={() => router.push(ROUTES.client(client.id))}
                      sx={{ cursor: 'pointer' }}
                    >
                      <TableCell sx={{ fontWeight: 600 }}>{client.name}</TableCell>
                      <TableCell sx={{ display: { xs: 'none', sm: 'table-cell' } }}>
                        {client.email ?? '–'}
                      </TableCell>
                      <TableCell align="right">{client.invoiceCount}</TableCell>
                      <TableCell
                        align="right"
                        className="tabular"
                        sx={{ display: { xs: 'none', md: 'table-cell' } }}
                      >
                        {formatMoneyWhole(client.paid)}
                      </TableCell>
                      <TableCell
                        align="right"
                        className="tabular"
                        sx={{
                          fontWeight: 600,
                          color: client.balance > 0 ? 'warning.main' : 'text.secondary',
                        }}
                      >
                        {client.balance > 0 ? formatMoneyWhole(client.balance) : 'Settled'}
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

      <ClientDialog
        open={adding}
        onClose={() => setAdding(false)}
        onSaved={(client) => router.push(ROUTES.client(client.id))}
      />
    </>
  );
}
