import type { ApiResponse, DashboardSummary } from '@invoicetrack/types';
import { getHttp } from '../http';

export const dashboardService = {
  async summary(): Promise<DashboardSummary> {
    const { data } = await getHttp().get<ApiResponse<DashboardSummary>>('/dashboard/summary');
    return data.data;
  },
};
