import type {
  ApiResponse,
  Client,
  ClientInput,
  ClientWithBalance,
  PaginatedResult,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export interface ClientListQuery {
  page?: number;
  pageSize?: number;
  search?: string;
}

export const clientsService = {
  async list(query: ClientListQuery = {}): Promise<PaginatedResult<ClientWithBalance>> {
    const { data } = await getHttp().get<ApiResponse<PaginatedResult<ClientWithBalance>>>(
      '/clients',
      {
        params: query,
      },
    );
    return data.data;
  },

  async get(id: string): Promise<ClientWithBalance> {
    const { data } = await getHttp().get<ApiResponse<ClientWithBalance>>(`/clients/${id}`);
    return data.data;
  },

  async create(input: ClientInput): Promise<Client> {
    const { data } = await getHttp().post<ApiResponse<Client>>('/clients', input);
    return data.data;
  },

  async update(id: string, input: ClientInput): Promise<Client> {
    const { data } = await getHttp().patch<ApiResponse<Client>>(`/clients/${id}`, input);
    return data.data;
  },

  async remove(id: string): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>(`/clients/${id}`);
    return data.data;
  },
};
