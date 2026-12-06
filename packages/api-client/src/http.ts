import axios, { type AxiosInstance } from 'axios';
import type { ApiError } from '@invoicetrack/types';

let instance: AxiosInstance | null = null;

export class ApiRequestError extends Error {
  constructor(
    message: string,
    public readonly statusCode: number,
    public readonly details?: unknown,
  ) {
    super(message);
    this.name = 'ApiRequestError';
  }
}

export interface HttpOptions {
  baseURL?: string;
  getToken?: () => string | null;
}

export function createHttp({ baseURL, getToken }: HttpOptions = {}): AxiosInstance {
  const http = axios.create({
    baseURL: baseURL ?? process.env.NEXT_PUBLIC_API_URL ?? 'http://localhost:4000/api',
    // Render's free tier can take a while to wake up
    timeout: 60_000,
    headers: { 'Content-Type': 'application/json' },
  });

  http.interceptors.request.use((config) => {
    const token = getToken?.();
    if (token) config.headers.Authorization = `Bearer ${token}`;
    return config;
  });

  http.interceptors.response.use(
    (response) => response,
    (error: unknown) => {
      if (axios.isAxiosError<ApiError>(error)) {
        throw new ApiRequestError(
          error.response?.data?.message ?? error.message,
          error.response?.status ?? 0,
          error.response?.data?.details,
        );
      }
      throw error;
    },
  );

  return http;
}

export function configureHttp(options: HttpOptions): AxiosInstance {
  instance = createHttp(options);
  return instance;
}

export function getHttp(): AxiosInstance {
  instance ??= createHttp();
  return instance;
}

export function getErrorMessage(error: unknown, fallback = 'Something went wrong'): string {
  if (error instanceof ApiRequestError) {
    return error.statusCode === 0 ? 'Could not reach the server' : error.message;
  }
  return error instanceof Error ? error.message : fallback;
}
