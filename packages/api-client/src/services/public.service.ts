import type { ApiResponse, PayInit, PayInput, PublicInvoice } from '@invoicetrack/types';
import { getHttp, resolveApiUrl } from '../http';

// The client opening an invoice link has no account, so none of these send a token
export const publicService = {
  async get(token: string): Promise<PublicInvoice> {
    const { data } = await getHttp().get<ApiResponse<PublicInvoice>>(`/public/invoices/${token}`, {
      timeout: 75_000,
    });
    return data.data;
  },

  async pay(token: string, input: PayInput): Promise<PayInit> {
    const { data } = await getHttp().post<ApiResponse<PayInit>>(
      `/public/invoices/${token}/pay`,
      input,
    );
    return data.data;
  },

  async verify(token: string, reference: string): Promise<PublicInvoice> {
    const { data } = await getHttp().post<ApiResponse<PublicInvoice>>(
      `/public/invoices/${token}/verify`,
      { reference },
    );
    return data.data;
  },

  pdfUrl(token: string): string {
    return `${resolveApiUrl()}/public/invoices/${token}/pdf`;
  },
};
