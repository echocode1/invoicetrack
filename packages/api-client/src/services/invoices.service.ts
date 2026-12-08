import type {
  ApiResponse,
  Invoice,
  InvoiceDetail,
  InvoiceInput,
  InvoiceListQuery,
  PaginatedResult,
  SendResult,
} from '@invoicetrack/types';
import { getHttp } from '../http';

// Sending can wait on PDF rendering and the mail server
const SLOW = { timeout: 45_000 };

export const invoicesService = {
  async list(query: InvoiceListQuery = {}): Promise<PaginatedResult<Invoice>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<Invoice>>>('/invoices', {
      params: query,
    });
    return data.data;
  },

  async exportCsv(query: InvoiceListQuery = {}): Promise<Blob> {
    const { data } = await getHttp().get<Blob>('/invoices/export/csv', {
      params: { status: query.status, search: query.search, clientId: query.clientId },
      responseType: 'blob',
      ...SLOW,
    });
    return data;
  },

  async get(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().get<ApiResponse<InvoiceDetail>>(`/invoices/${id}`);
    return data.data;
  },

  async create(input: InvoiceInput): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>('/invoices', input);
    return data.data;
  },

  async update(id: string, input: InvoiceInput): Promise<InvoiceDetail> {
    const { data } = await getHttp().put<ApiResponse<InvoiceDetail>>(`/invoices/${id}`, input);
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/invoices/${id}`);
    return data.data;
  },

  async void(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/void`);
    return data.data;
  },

  async markSent(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/mark-sent`);
    return data.data;
  },

  async send(id: string): Promise<SendResult> {
    const { data } = await getHttp().post<ApiResponse<SendResult>>(
      `/invoices/${id}/send`,
      {},
      SLOW,
    );
    return data.data;
  },

  async remind(id: string): Promise<SendResult> {
    const { data } = await getHttp().post<ApiResponse<SendResult>>(
      `/invoices/${id}/remind`,
      {},
      SLOW,
    );
    return data.data;
  },

  async duplicate(id: string): Promise<InvoiceDetail> {
    const { data } = await getHttp().post<ApiResponse<InvoiceDetail>>(`/invoices/${id}/duplicate`);
    return data.data;
  },

  async pdf(id: string): Promise<Blob> {
    const { data } = await getHttp().get<Blob>(`/invoices/${id}/pdf`, {
      responseType: 'blob',
      ...SLOW,
    });
    return data;
  },

  async createSampleSet(): Promise<{ created: number }> {
    const { data } = await getHttp().post<ApiResponse<{ created: number }>>('/invoices/samples');
    return data.data;
  },

  async clearSamples(): Promise<{ deleted: number }> {
    const { data } =
      await getHttp().delete<ApiResponse<{ deleted: number }>>('/invoices/samples/all');
    return data.data;
  },
};
