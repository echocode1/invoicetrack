'use client';

import AccountBalanceWalletOutlined from '@mui/icons-material/AccountBalanceWalletOutlined';
import AddRounded from '@mui/icons-material/AddRounded';
import CheckCircleOutline from '@mui/icons-material/CheckCircleOutline';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import ReceiptLongOutlined from '@mui/icons-material/ReceiptLongOutlined';
import ScheduleRounded from '@mui/icons-material/ScheduleRounded';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import Skeleton from '@mui/material/Skeleton';
import Stack from '@mui/material/Stack';
import {
  getErrorMessage,
  useClearSampleInvoices,
  useCreateSampleSet,
  useDashboardSummary,
} from '@invoicetrack/api-client';
import { EmptyState, useToast } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ButtonLink } from '@/components/ButtonLink';
import { useAuth } from '@/features/auth/AuthProvider';
import { ROUTES } from '@/lib/routes';
import { IncomeChart } from './IncomeChart';
import { PageHeader, QueryError } from './parts';
import { RecentInvoices } from './RecentInvoices';
import { StatCard } from './StatCard';
import { StatusBreakdown } from './StatusBreakdown';
import { TopClients } from './TopClients';

function greeting(name?: string | null): string {
  const hour = new Date().getHours();
  const part = hour < 12 ? 'Good morning' : hour < 18 ? 'Good afternoon' : 'Good evening';
  const first = name?.trim().split(/\s+/)[0];
  return first ? `${part}, ${first}` : part;
}

function LoadingState() {
  return (
    <>
      <Box
        sx={{
          display: 'grid',
          gap: 2,
          gridTemplateColumns: { xs: 'repeat(2, minmax(0, 1fr))', lg: 'repeat(4, minmax(0, 1fr))' },
        }}
      >
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} variant="rounded" height={104} />
        ))}
      </Box>
      <Box sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', lg: '1.5fr 1fr' } }}>
        <Skeleton variant="rounded" height={290} />
        <Skeleton variant="rounded" height={290} />
      </Box>
      <Skeleton variant="rounded" height={260} />
    </>
  );
}

export function OverviewPage() {
  const { user } = useAuth();
  const toast = useToast();
  const summary = useDashboardSummary();
  const load = useCreateSampleSet();
  const clear = useClearSampleInvoices();

  const loadSamples = () =>
    load.mutate(undefined, {
      onSuccess: ({ created }) => toast.success(`Added ${created} sample invoices`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const clearSamples = () =>
    clear.mutate(undefined, {
      onSuccess: ({ deleted }) => toast.info(`Removed ${deleted} invoices`),
      onError: (error) => toast.error(getErrorMessage(error)),
    });

  const data = summary.data;
  const empty = data?.invoiceCount === 0;
  const money = (amount: number) => formatMoneyWhole(amount, data?.currency);

  return (
    <>
      <PageHeader
        title={greeting(user?.name)}
        subtitle="Here is where your invoices and payments stand."
        action={
          <>
            {data && !empty && (
              <Button
                variant="outlined"
                startIcon={<DeleteOutlineRounded />}
                onClick={clearSamples}
                disabled={clear.isPending}
              >
                Remove sample data
              </Button>
            )}
            <ButtonLink href={ROUTES.newInvoice} variant="contained" startIcon={<AddRounded />}>
              New invoice
            </ButtonLink>
          </>
        }
      />

      {summary.isPending && <LoadingState />}

      {summary.isError && (
        <QueryError
          message={getErrorMessage(summary.error, 'Could not load your dashboard')}
          onRetry={() => void summary.refetch()}
        />
      )}

      {data && (
        <>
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
              label="Outstanding"
              value={money(data.outstanding)}
              hint="Still to be paid"
              icon={<AccountBalanceWalletOutlined fontSize="small" />}
            />
            <StatCard
              index={1}
              tone="error"
              label="Overdue"
              value={money(data.overdue)}
              hint={`${data.overdueCount} invoice${data.overdueCount === 1 ? '' : 's'} late`}
              icon={<ScheduleRounded fontSize="small" />}
            />
            <StatCard
              index={2}
              tone="success"
              label="Paid this month"
              value={money(data.paidThisMonth)}
              hint="Collected so far"
              icon={<CheckCircleOutline fontSize="small" />}
            />
            <StatCard
              index={3}
              tone="info"
              label="Invoices"
              value={String(data.invoiceCount)}
              hint="All time"
              icon={<ReceiptLongOutlined fontSize="small" />}
            />
          </Box>

          {empty ? (
            <Card>
              <CardContent>
                <EmptyState
                  title="No invoices yet"
                  description="Write your first invoice, or load sample data to see the dashboard filled in."
                  action={
                    <Stack direction="row" spacing={1}>
                      <ButtonLink href={ROUTES.newInvoice} variant="contained">
                        Create an invoice
                      </ButtonLink>
                      <Button variant="outlined" onClick={loadSamples} disabled={load.isPending}>
                        {load.isPending ? 'Loading...' : 'Load sample data'}
                      </Button>
                    </Stack>
                  }
                />
              </CardContent>
            </Card>
          ) : (
            <>
              <Box
                sx={{
                  display: 'grid',
                  gap: 2,
                  gridTemplateColumns: { xs: 'minmax(0, 1fr)', lg: '1.5fr 1fr' },
                }}
              >
                <IncomeChart months={data.monthly} />
                <StatusBreakdown counts={data.byStatus} />
              </Box>
              <TopClients clients={data.topClients} />
              <RecentInvoices invoices={data.recent} />
            </>
          )}
        </>
      )}
    </>
  );
}
