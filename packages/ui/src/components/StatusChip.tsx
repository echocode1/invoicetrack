'use client';

import Chip, { type ChipProps } from '@mui/material/Chip';
import type { InvoiceStatus } from '@invoicetrack/types';
import { titleCase } from '@invoicetrack/utils';

const colors: Record<InvoiceStatus, ChipProps['color']> = {
  DRAFT: 'default',
  SENT: 'info',
  PARTIALLY_PAID: 'warning',
  PAID: 'success',
  OVERDUE: 'error',
  VOID: 'default',
};

export function StatusChip({ status }: { status: InvoiceStatus }) {
  return (
    <Chip
      size="small"
      label={titleCase(status)}
      color={colors[status]}
      variant={status === 'VOID' ? 'outlined' : 'filled'}
    />
  );
}
