import axios, { type AxiosError, type AxiosInstance } from 'axios';
import type { ApiError } from '@invoicetrack/types';

let instance: AxiosInstance | null = null;
let lastApiNoticeAt = 0;

const SERVER_UNAVAILABLE_MESSAGE =
  'We’ll be right back. The server is temporarily unavailable while we perform a routine check. Please try again shortly.';

function notifyApiError(message: string): void {
  if (typeof window === 'undefined') return;
  const now = Date.now();
  if (now - lastApiNoticeAt < 1_000) return;
  lastApiNoticeAt = now;
  window.dispatchEvent(new CustomEvent('invoicetrack:api-error', { detail: message }));
}

export class ApiRequestError extends Error {
  constructor(
    message: string,
    public readonly statusCode: number,
    public readonly details?: unknown,
    public readonly code?: string,
  ) {
    super(message);
    this.name = 'ApiRequestError';
  }
}

export interface HttpOptions {
  baseURL?: string;
  getToken?: () => string | null;
  onUnauthorized?: () => void;
}

// The API address is fixed at build time, only development may assume a local one
export function resolveApiUrl(value = process.env.NEXT_PUBLIC_API_URL): string {
  const url = value?.trim().replace(/\/+$/, '');
  if (url) return url;
  return process.env.NODE_ENV === 'production' ? '' : 'http://localhost:4000/api';
}

function toRequestError(error: AxiosError<ApiError>, baseURL: string): ApiRequestError {
  const { response } = error;
  if (!response) {
    const timedOut = error.code === 'ECONNABORTED' || error.code === 'ETIMEDOUT';
    return new ApiRequestError(
      timedOut
        ? `The server at ${baseURL} took too long to answer. It may still be waking up. Try again.`
        : `No answer from ${baseURL}. Check your connection. If you manage this site, check that the API is running and that CORS_ORIGIN includes this website.`,
      0,
      undefined,
      timedOut ? 'TIMEOUT' : 'NETWORK_ERROR',
    );
  }
  const body = response.data;
  const first = Array.isArray(body?.details) ? String(body.details[0]) : undefined;
  return new ApiRequestError(
    first ??
      body?.message ??
      `The server at ${baseURL} answered ${response.status} without details. Check that the API address ends in /api.`,
    response.status,
    body?.details,
    body?.code,
  );
}

export function createHttp({ baseURL, getToken, onUnauthorized }: HttpOptions = {}): AxiosInstance {
  const url = baseURL ?? resolveApiUrl();
  const http = axios.create({
    baseURL: url,
    timeout: 15_000,
    headers: { 'Content-Type': 'application/json' },
  });

  http.interceptors.request.use((config) => {
    if (!url) {
      const message =
        'This website has no API address. Set NEXT_PUBLIC_API_URL in the hosting settings and redeploy.';
      notifyApiError(message);
      throw new ApiRequestError(message, 0, undefined, 'API_URL_MISSING');
    }
    const token = getToken?.();
    if (token) config.headers.Authorization = `Bearer ${token}`;
    return config;
  });

  http.interceptors.response.use(
    (response) => response,
    (error: unknown) => {
      if (axios.isAxiosError<ApiError>(error)) {
        if (error.response?.status === 401 && getToken?.()) onUnauthorized?.();
        const requestError = toRequestError(error, url);
        notifyApiError(
          !error.response || error.response.status >= 500
            ? SERVER_UNAVAILABLE_MESSAGE
            : requestError.message,
        );
        throw requestError;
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
  if (error instanceof ApiRequestError) return '';
  return error instanceof Error && error.message ? error.message : fallback;
}
