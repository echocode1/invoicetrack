'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import AddRounded from '@mui/icons-material/AddRounded';
import ArrowBackRounded from '@mui/icons-material/ArrowBackRounded';
import DeleteOutlineRounded from '@mui/icons-material/DeleteOutlineRounded';
import EditOutlined from '@mui/icons-material/EditOutlined';
import Box from '@mui/material/Box';
import Button from '@mui/material/Button';
import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import CardHeader from '@mui/material/CardHeader';
import Skeleton from '@mui/material/Skeleton';
import Typography from '@mui/material/Typography';
import { getErrorMessage, useClient, useDeleteClient, useInvoices } from '@invoicetrack/api-client';
import { useToast } from '@invoicetrack/ui';
import { formatMoneyWhole } from '@invoicetrack/utils';
import { ButtonLink } from '@/components/ButtonLink';
import { ConfirmDialog } from '@/components/ConfirmDialog';
import { PageHeader, QueryError } from '@/features/dashboard/parts';
import { InvoiceTable } from '@/features/invoices/InvoiceTable';
import { StatCard } from '@/features/dashboard/StatCard';
import { ROUTES } from '@/lib/routes';
import { ClientDialog } from './ClientDialog';

function Detail({ label, value }: { label: string; value?: string | null }) {
  return (
    <Box>
      <Typography variant="caption" color="text.secondary">
        {label}
      </Typography>
      <Typography sx={{ whiteSpace: 'pre-line' }}>{value || '–'}</Typography>
    </Box>
  );
}

export function ClientDetailPage({ id }: { id: string }) {
  const router = useRouter();
  const toast = useToast();
  const client = useClient(id);
  const invoices = useInvoices({ clientId: id, pageSize: 50 });
  const remove = useDeleteClient();
  const [editing, setEditing] = useState(false);
  const [confirming, setConfirming] = useState(false);

  if (client.isPending) return <Skeleton variant="rounded" height={320} />;
  if (client.isError) {
    return (
      <QueryError
        message={getErrorMessage(client.error, 'Could not load this client')}
        onRetry={() => void client.refetch()}
      />
    );
  }
  const data = client.data;

  return (
    <>
      <Button
        startIcon={<ArrowBackRounded />}
        onClick={() => router.push(ROUTES.clients)}
        sx={{ justifySelf: 'start', ml: -1 }}
      >
        All clients
      </Button>
      <PageHeader
        title={data.name}
        subtitle={data.email ?? 'No email on file'}
        action={
          <>
            <Button
              variant="outlined"
              startIcon={<EditOutlined />}
              onClick={() => setEditing(true)}
            >
              Edit
            </Button>
            <Button
              variant="outlined"
              color="error"
              startIcon={<DeleteOutlineRounded />}
              onClick={() => setConfirming(true)}
            >
              Delete
            </Button>
            <ButtonLink
              href={`${ROUTES.newInvoice}?client=${data.id}`}
              variant="contained"
              startIcon={<AddRounded />}
            >
              New invoice
            </ButtonLink>
          </>
        }
      />

      <Box
        sx={{
          display: 'grid',
          gap: 2,
          gridTemplateColumns: { xs: 'repeat(2, minmax(0, 1fr))', lg: 'repeat(3, minmax(0, 1fr))' },
        }}
      >
        <StatCard
          index={0}
          label="Billed"
          value={formatMoneyWhole(data.billed)}
          hint="Sent invoices"
          icon={null}
          tone="info"
        />
        <StatCard
          index={1}
          label="Paid"
          value={formatMoneyWhole(data.paid)}
          hint="Received so far"
          icon={null}
          tone="success"
        />
        <StatCard
          index={2}
          label="Owes you"
          value={formatMoneyWhole(data.balance)}
          hint={data.balance > 0 ? 'Still to collect' : 'All settled'}
          icon={null}
          tone={data.balance > 0 ? 'error' : 'primary'}
        />
      </Box>

      <Card>
        <CardHeader title="Details" />
        <CardContent
          sx={{ display: 'grid', gap: 2, gridTemplateColumns: { xs: '1fr', sm: 'repeat(2, 1fr)' } }}
        >
          <Detail label="Email" value={data.email} />
          <Detail label="Phone" value={data.phone} />
          <Detail label="Address" value={data.address} />
          <Detail label="Private notes" value={data.notes} />
        </CardContent>
      </Card>

      <Card>
        <CardHeader title="Invoices" />
        <CardContent>
          {invoices.isPending ? (
            <Skeleton variant="rounded" height={140} />
          ) : invoices.data && invoices.data.items.length > 0 ? (
            <InvoiceTable invoices={invoices.data.items} hideClient />
          ) : (
            <Typography color="text.secondary" variant="body2">
              No invoices for this client yet.
            </Typography>
          )}
        </CardContent>
      </Card>

      <ClientDialog open={editing} client={data} onClose={() => setEditing(false)} />
      <ConfirmDialog
        open={confirming}
        title="Delete this client?"
        body="This cannot be undone. A client with invoices cannot be deleted, so delete or void those first."
        confirmLabel="Delete client"
        busy={remove.isPending}
        onClose={() => setConfirming(false)}
        onConfirm={() =>
          remove.mutate(data.id, {
            onSuccess: () => {
              toast.info('Client deleted');
              router.push(ROUTES.clients);
            },
            onError: (error) => {
              setConfirming(false);
              toast.error(getErrorMessage(error));
            },
          })
        }
      />
    </>
  );
}
