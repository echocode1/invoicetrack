import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { settingsService } from '../services/settings.service';
import { queryKeys } from '../query-keys';

export function useBusinessProfile() {
  return useQuery({ queryKey: queryKeys.settings, queryFn: settingsService.getProfile });
}

export function useSaveBusinessProfile() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: settingsService.saveProfile,
    onSuccess: (profile) => queryClient.setQueryData(queryKeys.settings, profile),
  });
}

export function useUpdateAccount() {
  return useMutation({ mutationFn: settingsService.updateAccount });
}

export function useChangePassword() {
  return useMutation({ mutationFn: settingsService.changePassword });
}

export function useDeleteAccount() {
  return useMutation({ mutationFn: settingsService.deleteAccount });
}
