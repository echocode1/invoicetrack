'use client';

import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useState,
  type ReactNode,
} from 'react';
import { useQueryClient } from '@tanstack/react-query';
import { ApiRequestError, authService, configureHttp } from '@invoicetrack/api-client';
import type { AuthResponse, AuthUser, LoginInput, SignUpInput } from '@invoicetrack/types';
import { clearToken, getToken, setToken } from '@/lib/token';

type Status = 'loading' | 'authenticated' | 'anonymous' | 'unreachable';

interface AuthState {
  user: AuthUser | null;
  status: Status;
  login: (input: LoginInput) => Promise<void>;
  signUp: (input: SignUpInput) => Promise<void>;
  logout: () => void;
  updateUser: (user: AuthUser) => void;
  retry: () => void;
}

const AuthContext = createContext<AuthState | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const [user, setUser] = useState<AuthUser | null>(null);
  const [status, setStatus] = useState<Status>('loading');
  const [attempt, setAttempt] = useState(0);

  const logout = useCallback(() => {
    clearToken();
    queryClient.clear();
    setUser(null);
    setStatus('anonymous');
  }, [queryClient]);

  useEffect(() => {
    configureHttp({ getToken, onUnauthorized: logout });
    if (!getToken()) {
      setStatus('anonymous');
      return;
    }

    let cancelled = false;
    setStatus('loading');
    authService
      .me()
      .then((me) => {
        if (cancelled) return;
        setUser(me);
        setStatus('authenticated');
      })
      .catch((error: unknown) => {
        if (cancelled) return;
        if (error instanceof ApiRequestError && error.statusCode === 401) logout();
        else setStatus('unreachable');
      });
    return () => {
      cancelled = true;
    };
  }, [attempt, logout]);

  const complete = useCallback(
    (response: AuthResponse) => {
      setToken(response.token);
      queryClient.clear();
      setUser(response.user);
      setStatus('authenticated');
    },
    [queryClient],
  );

  const value = useMemo<AuthState>(
    () => ({
      user,
      status,
      logout,
      updateUser: setUser,
      login: async (input) => complete(await authService.login(input)),
      signUp: async (input) => complete(await authService.signUp(input)),
      retry: () => setAttempt((n) => n + 1),
    }),
    [user, status, logout, complete],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthState {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used inside AuthProvider');
  return context;
}
