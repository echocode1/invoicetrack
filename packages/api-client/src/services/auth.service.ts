import type {
  ApiResponse,
  AuthResponse,
  AuthUser,
  ForgotPasswordInput,
  LoginInput,
  ResetPasswordInput,
  SignUpInput,
} from '@invoicetrack/types';
import { getHttp } from '../http';

// The first request after idle can wait on Render waking up
const WAKE = { timeout: 75_000 };

export const authService = {
  async signUp(input: SignUpInput): Promise<AuthResponse> {
    const { data } = await getHttp().post<ApiResponse<AuthResponse>>('/auth/signup', input, WAKE);
    return data.data;
  },

  async login(input: LoginInput): Promise<AuthResponse> {
    const { data } = await getHttp().post<ApiResponse<AuthResponse>>('/auth/login', input, WAKE);
    return data.data;
  },

  async me(): Promise<AuthUser> {
    const { data } = await getHttp().get<ApiResponse<AuthUser>>('/auth/me', WAKE);
    return data.data;
  },

  async forgotPassword(input: ForgotPasswordInput): Promise<{ sent: true }> {
    const { data } = await getHttp().post<ApiResponse<{ sent: true }>>(
      '/auth/forgot-password',
      input,
      WAKE,
    );
    return data.data;
  },

  async resetPassword(input: ResetPasswordInput): Promise<{ reset: true }> {
    const { data } = await getHttp().post<ApiResponse<{ reset: true }>>(
      '/auth/reset-password',
      input,
      WAKE,
    );
    return data.data;
  },
};
