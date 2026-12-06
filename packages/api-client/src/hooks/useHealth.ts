import { useQuery } from '@tanstack/react-query';
import { healthService } from '../services/health.service';
import { queryKeys } from '../query-keys';

export function useHealth() {
  return useQuery({ queryKey: queryKeys.health, queryFn: healthService.get });
}

export function useDbHealth() {
  return useQuery({ queryKey: queryKeys.dbHealth, queryFn: healthService.getDb });
}
