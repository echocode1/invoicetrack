import type { ApiResponse, DbHealthStatus, HealthStatus } from '@invoicetrack/types';
import { getHttp } from '../http';

export const healthService = {
  async get(): Promise<HealthStatus> {
    const { data } = await getHttp().get<ApiResponse<HealthStatus>>('/health');
    return data.data;
  },

  async getDb(): Promise<DbHealthStatus> {
    const { data } = await getHttp().get<ApiResponse<DbHealthStatus>>('/health/db');
    return data.data;
  },
};
