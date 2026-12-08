import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import type { ClientInput } from '@invoicetrack/types';
import { clientsService, type ClientListQuery } from '../services/clients.service';
import { queryKeys } from '../query-keys';

export function useClients(query: ClientListQuery = {}) {
  return useQuery({
    queryKey: queryKeys.clients.list(query),
    queryFn: () => clientsService.list(query),
    placeholderData: keepPreviousData,
  });
}

export function useClient(id: string) {
  return useQuery({
    queryKey: queryKeys.clients.detail(id),
    queryFn: () => clientsService.get(id),
  });
}

function useInvalidateClients() {
  const queryClient = useQueryClient();
  return () =>
    Promise.all([
      queryClient.invalidateQueries({ queryKey: queryKeys.clients.all }),
      queryClient.invalidateQueries({ queryKey: queryKeys.invoices.all }),
    ]);
}

export function useCreateClient() {
  const invalidate = useInvalidateClients();
  return useMutation({ mutationFn: clientsService.create, onSuccess: invalidate });
}

export function useUpdateClient(id: string) {
  const invalidate = useInvalidateClients();
  return useMutation({
    mutationFn: (input: ClientInput) => clientsService.update(id, input),
    onSuccess: invalidate,
  });
}

export function useDeleteClient() {
  const invalidate = useInvalidateClients();
  return useMutation({ mutationFn: clientsService.remove, onSuccess: invalidate });
}
