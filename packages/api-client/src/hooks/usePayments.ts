import { keepPreviousData, useMutation, useQuery } from '@tanstack/react-query';
import type { PaymentListQuery, RecordPaymentInput } from '@invoicetrack/types';
import { paymentsService } from '../services/payments.service';
import { queryKeys } from '../query-keys';
import { useInvalidateBilling } from './useInvoices';

export function usePayments(query: PaymentListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.payments.list(query),
    queryFn: () => paymentsService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function usePaymentSummary() {
  return useQuery({ queryKey: queryKeys.payments.summary, queryFn: paymentsService.summary });
}

export function useRecordPayment(invoiceId: string) {
  const invalidate = useInvalidateBilling();
  return useMutation({
    mutationFn: (input: RecordPaymentInput) => paymentsService.record(invoiceId, input),
    onSuccess: invalidate,
  });
}

export function useDeletePayment() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: paymentsService.remove, onSuccess: invalidate });
}
