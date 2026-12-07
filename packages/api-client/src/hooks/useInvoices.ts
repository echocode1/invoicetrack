import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { invoicesService } from '../services/invoices.service';
import { queryKeys } from '../query-keys';

export function useInvoices(page = 1, pageSize = 10) {
  return useQuery({
    queryKey: queryKeys.invoices.list(page, pageSize),
    queryFn: () => invoicesService.list(page, pageSize),
  });
}

function useInvalidateInvoices() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.dashboard }),
    ]);
}

export function useCreateSampleInvoice() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.createSample, onSuccess: invalidate });
}

export function useCreateSampleSet() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.createSampleSet, onSuccess: invalidate });
}

export function useClearSampleInvoices() {
  const invalidate = useInvalidateInvoices();
  return useMutation({ mutationFn: invoicesService.clearSamples, onSuccess: invalidate });
}
