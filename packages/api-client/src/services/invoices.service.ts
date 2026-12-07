import type { ApiResponse, Invoice, PaginatedResult } from '@invoicetrack/types';
import { getHttp } from '../http';

export const invoicesService = {
  async list(page = 1, pageSize = 10): Promise<PaginatedResult<Invoice>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Invoice>>>('/invoices', {
      params: { page, pageSize },
    });
    return data.data;
  },

  async createSample(): Promise<Invoice> {
    const { data } = await getHttp().post<ApiResponse<Invoice>>('/invoices/sample');
    return data.data;
  },

  async createSampleSet(): Promise<{ created: number }> {
    const { data } = await getHttp().post<ApiResponse<{ created: number }>>('/invoices/samples');
    return data.data;
  },

  async clearSamples(): Promise<{ deleted: number }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: number }>>('/invoices/samples');
    return data.data;
  },
};
