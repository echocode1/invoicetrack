import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { InvoiceInput, InvoiceListQuery } from '@invoicetrack/types';
import { invoicesService } from '../services/invoices.service';
import { queryKeys } from '../query-keys';

export function useInvoices(query: InvoiceListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.invoices.list(query),
    queryFn: () => invoicesService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function useInvoice(id: string) {
  return useQuery({
    queryKey: queryKeys.invoices.detail(id),
    queryFn: () => invoicesService.get(id),
  });
}

// Invoices feed the dashboard, the client balances and the payments page
export function useInvalidateBilling() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.clients.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.payments.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard }),
    ]);
}

export function useCreateInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.create, onSuccess: invalidate });
}

export function useUpdateInvoice(id: string) {
  const invalidate = useInvalidateBilling();
  return useMutation({
    mutationFn: (input: InvoiceInput) => invoicesService.update(id, input),
    onSuccess: invalidate,
  });
}

export function useDeleteInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.remove, onSuccess: invalidate });
}

export function useVoidInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.void, onSuccess: invalidate });
}

export function useMarkInvoiceSent() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.markSent, onSuccess: invalidate });
}

export function useSendInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.send, onSuccess: invalidate });
}

export function useRemindInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.remind, onSuccess: invalidate });
}

export function useDuplicateInvoice() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.duplicate, onSuccess: invalidate });
}

export function useCreateSampleSet() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.createSampleSet, onSuccess: invalidate });
}

export function useClearSampleInvoices() {
  const invalidate = useInvalidateBilling();
  return useMutation({ mutationFn: invoicesService.clearSamples, onSuccess: invalidate });
}
