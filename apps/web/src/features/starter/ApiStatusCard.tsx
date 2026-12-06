'use client';

import RefreshRounded from '@mui/icons-material/RefreshRounded';
import Button from '@mui/material/Button';
import { useDbHealth, useHealth } from '@invoicetrack/api-client';
import { SectionCard, StatusRow, type ServiceState } from '@invoicetrack/ui';

function toState(isPending: boolean, isError: boolean): ServiceState {
  if (isPending) return 'loading';
  return isError ? 'error' : 'ok';
}

export function ApiStatusCard() {
  const api = useHealth();
  const db = useDbHealth();

  const refetch = () => {
    void api.refetch();
    void db.refetch();
  };

  return (
    <SectionCard
      title="Live checks"
      subtitle="Browser to API to database"
      action={
        <Button size="small" variant="outlined" startIcon={<RefreshRounded />} onClick={refetch}>
          Recheck
        </Button>
      }
    >
      <StatusRow
        label="API"
        state={toState(api.isPending, api.isError)}
        detail={
          api.isError ? 'Could not reach the API, check NEXT_PUBLIC_API_URL' : api.data?.message
        }
      />
      <StatusRow
        label="Database"
        state={toState(db.isPending, db.isError)}
        detail={
          db.isError
            ? 'Database not reachable'
            : `Connected, ${db.data?.latencyMs ?? 0} ms round trip`
        }
      />
    </SectionCard>
  );
}
