import type {
  ApiResponse,
  PaginatedResult,
  Payment,
  PaymentListQuery,
  PaymentMethod,
  PaymentSummary,
  RecordPaymentInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export const paymentsService = {
  async list(query: PaymentListQuery = {}): Promise<PaginatedResult<Payment>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Payment>>>('/payments', {
      params: query,
    });
    return data.data;
  },

  async exportCsv(method?: PaymentMethod): Promise<Blob> {
    const { data } = await getHttp().get<Blob>('/payments/export/csv', {
      params: { method },
      responseType: 'blob',
      timeout: 45_000,
    });
    return data;
  },

  async summary(): Promise<PaymentSummary> {
    const { data } = await getHttp().get<ApiResponse<PaymentSummary>>('/payments/summary');
    return data.data;
  },

  async record(invoiceId: string, input: RecordPaymentInput): Promise<Payment> {
    const { data } = await getHttp().post<ApiResponse<Payment>>(
      `/invoices/${invoiceId}/payments`,
      input,
    );
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/payments/${id}`);
    return data.data;
  },
};
