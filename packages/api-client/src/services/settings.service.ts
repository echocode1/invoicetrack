import type {
  ApiResponse,
  AuthUser,
  BusinessProfile,
  BusinessProfileInput,
  ChangePasswordInput,
  DeleteAccountInput,
  UpdateAccountInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

export const settingsService = {
  async getProfile(): Promise<BusinessProfile> {
    const { data } = await getHttp().get<ApiResponse<BusinessProfile>>('/settings/profile');
    return data.data;
  },

  async saveProfile(input: BusinessProfileInput): Promise<BusinessProfile> {
    const { data } = await getHttp().put<ApiResponse<BusinessProfile>>('/settings/profile', input);
    return data.data;
  },

  async updateAccount(input: UpdateAccountInput): Promise<AuthUser> {
    const { data } = await getHttp().patch<ApiResponse<AuthUser>>('/auth/me', input);
    return data.data;
  },

  async changePassword(input: ChangePasswordInput): Promise<{ changed: true }> {
    const { data } = await getHttp().post<ApiResponse<{ changed: true }>>(
      '/auth/change-password',
      input,
    );
    return data.data;
  },

  async deleteAccount(input: DeleteAccountInput): Promise<{ deleted: true }> {
    const { data } = await getHttp().delete<ApiResponse<{ deleted: true }>>('/auth/me', {
      data: input,
    });
    return data.data;
  },
};
