import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { PayInput } from '@invoicetrack/types';
import { publicService } from '../services/public.service';
import { queryKeys } from '../query-keys';

export function usePublicInvoice(token: string) {
  return useQuery({
    queryKey: queryKeys.publicInvoice(token),
    queryFn: () => publicService.get(token),
    retry: 0,
  });
}

export function usePayInvoice(token: string) {
  return useMutation({ mutationFn: (input: PayInput) => publicService.pay(token, input) });
}

export function useVerifyPayment(token: string) {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (reference: string) => publicService.verify(token, reference),
    onSuccess: (invoice) => queryClient.setQueryData(queryKeys.publicInvoice(token), invoice),
  });
}
