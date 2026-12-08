'use client';

import { useState } from 'react';
import AddRounded from '@mui/icons-material/AddRounded';
import SearchRounded from '@mui/icons-material/SearchRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import InputAdornment from '@mui/material/InputAdornment';
import Skeleton from '@mui/material/Skeleton';
import Tab from '@mui/material/Tab';
import Tabs from '@mui/material/Tabs';
import TextField from '@mui/material/TextField';
import Typography from '@mui/material/Typography';
import { getErrorMessage, invoicesService, useInvoices } from '@invoicetrack/api-client';
import type { InvoiceStatus } from '@invoicetrack/types';
import { EmptyState } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ExportButton } from '@/components/ExportButton';
import { Pager } from '@/components/Pager';
import { useDebounced } from '@/components/useDebounced';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { ROUTES } from '@/lib/routes';
import { InvoiceTable } from './InvoiceTable';

const PAGE_SIZE = 10;

const tabs: { value: InvoiceStatus | 'ALL'; label: string }[] = [
  { value: 'ALL', label: 'All' },
  { value: 'DRAFT', label: 'Draft' },
  { value: 'SENT', label: 'Sent' },
  { value: 'PARTIALLY_PAID', label: 'Part paid' },
  { value: 'OVERDUE', label: 'Overdue' },
  { value: 'PAID', label: 'Paid' },
  { value: 'VOID', label: 'Void' },
];

export function InvoicesPage() {
  const [status, setStatus] = useState<InvoiceStatus | 'ALL'>('ALL');
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const term = useDebounced(search.trim());
  const invoices = useInvoices({
    page,
    pageSize: PAGE_SIZE,
    status: status === 'ALL' ? undefined : status,
    search: term || undefined,
  });
  const data = invoices.data;
  const filtering = status !== 'ALL' || term !== '';
  const nothingYet = data && data.total === 0 && !filtering;

  return (
    <>
      <PageHeader
        title="Invoices"
        subtitle="Create, send and follow every invoice."
        action={
          <>
            <ExportButton
              name="invoices"
              load={() =>
                invoicesService.exportCsv({
                  status: status === 'ALL' ? undefined : status,
                  search: term || undefined,
                })
              }
            />
            <ButtonLink href={ROUTES.newInvoice} variant="contained" startIcon={<AddRounded />}>
              New invoice
            </ButtonLink>
          </>
        }
      />

      {invoices.isError && (
        <QueryError
          message={getErrorMessage(invoices.error)}
          onRetry={() => void invoices.refetch()}
        />
      )}

      {nothingYet ? (
        <Card sx={{ p: 2 }}>
          <EmptyState
            title="No invoices yet"
            description="Add a client, then write your first invoice. It takes about a minute."
            action={
              <ButtonLink href={ROUTES.newInvoice} variant="contained">
                Create an invoice
              </ButtonLink>
            }
          />
        </Card>
      ) : (
        <Card>
          <Box
            sx={{
              px: 2,
              pt: 1,
              display: 'flex',
              flexDirection: { xs: 'column', md: 'row' },
              gap: 1,
              alignItems: { md: 'center' },
            }}
          >
            <Tabs
              value={status}
              onChange={(_, value: InvoiceStatus | 'ALL') => {
                setStatus(value);
                setPage(1);
              }}
              variant="scrollable"
              scrollButtons="auto"
              aria-label="Filter by status"
              sx={{ flex: 1, minWidth: 0 }}
            >
              {tabs.map((tab) => (
                <Tab key={tab.value} value={tab.value} label={tab.label} />
              ))}
            </Tabs>
            <TextField
              placeholder="Search number or client"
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
              sx={{ minWidth: { md: 260 }, mb: { xs: 1, md: 0 } }}
            />
          </Box>

          {invoices.isPending ? (
            <Box sx={{ p: 2 }}>
              <Skeleton variant="rounded" height={260} />
            </Box>
          ) : data && data.items.length === 0 ? (
            <Box sx={{ p: 4, textAlign: 'center' }}>
              <Typography color="text.secondary">No invoices match these filters.</Typography>
              <Button
                sx={{ mt: 1 }}
                onClick={() => {
                  setStatus('ALL');
                  setSearch('');
                }}
              >
                Clear filters
              </Button>
            </Box>
          ) : (
            data && <InvoiceTable invoices={data.items} />
          )}
          {data && <Pager total={data.total} page={page} pageSize={PAGE_SIZE} onPage={setPage} />}
        </Card>
      )}
    </>
  );
}
