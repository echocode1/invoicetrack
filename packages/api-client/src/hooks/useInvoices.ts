import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { invoicesService } from '../services/invoices.service';
import { queryKeys } from '../query-keys';

export function useInvoices(page = 1, pageSize = 10) {
  return useQuery({
    queryKey: queryKeys.invoices.list(page, pageSize),
    queryFn: () => invoicesService.list(page, pageSize),
  });
}

export function useCreateSampleInvoice() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: invoicesService.createSample,
    onSuccess: () => queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
  });
}

export function useClearSampleInvoices() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: invoicesService.clearSamples,
    onSuccess: () => queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
  });
}
