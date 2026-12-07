'use client';

import Card from '@mui/material/Card';
import CardContent from '@mui/material/CardContent';
import { EmptyState } from '@invoicetrack/ui';
import { ButtonLink } from '@/components/ButtonLink';
import { ROUTES } from '@/lib/routes';
import { PageHeader } from './parts';

export function ComingNext({ title, description }: { title: string; description: string }) {
  return (
    <>
      <PageHeader title={title} />
      <Card>
        <CardContent>
          <EmptyState
            title="Coming in the next release"
            description={description}
            action={
              <ButtonLink href={ROUTES.dashboard} variant="outlined">
                Back to overview
              </ButtonLink>
            }
          />
        </CardContent>
      </Card>
    </>
  );
}
