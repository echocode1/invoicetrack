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
import Alert, { type AlertColor } from '@mui/material/Alert';
import Snackbar from '@mui/material/Snackbar';

interface ToastItem {
  id: number;
  message: string;
  severity: AlertColor;
}

interface ToastApi {
  success: (message: string) => void;
  error: (message: string) => void;
  info: (message: string) => void;
}

const ToastContext = createContext<ToastApi | null>(null);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [queue, setQueue] = useState<ToastItem[]>([]);
  const [open, setOpen] = useState(false);

  const push = useCallback((severity: AlertColor, message: string) => {
    if (!message.trim()) return;
    setQueue((items) => [...items, { id: Date.now() + Math.random(), message, severity }]);
    setOpen(true);
  }, []);

  useEffect(() => {
    const handleApiError = (event: Event) => {
      const message = (event as CustomEvent<string>).detail;
      if (message) push('error', message);
    };
    window.addEventListener('invoicetrack:api-error', handleApiError);
    return () => {
      window.removeEventListener('invoicetrack:api-error', handleApiError);
    };
  }, [push]);

  const api = useMemo<ToastApi>(
    () => ({
      success: (message) => push('success', message),
      error: (message) => push('error', message),
      info: (message) => push('info', message),
    }),
    [push],
  );

  const current = queue[0];

  const handleClose = (_: unknown, reason?: string) => {
    if (reason === 'clickaway') return;
    setOpen(false);
  };

  const handleExited = () => {
    setQueue((items) => items.slice(1));
    setOpen(true);
  };

  return (
    <ToastContext.Provider value={api}>
      {children}
      <Snackbar
        key={current?.id}
        open={open && Boolean(current)}
        autoHideDuration={current?.severity === 'error' ? 6000 : 3500}
        anchorOrigin={{ vertical: 'top', horizontal: 'right' }}
        onClose={handleClose}
        slotProps={{ transition: { onExited: handleExited } }}
      >
        <Alert
          severity={current?.severity ?? 'info'}
          variant="standard"
          onClose={() => setOpen(false)}
          sx={{ minWidth: 280, boxShadow: 8, border: 1, borderColor: 'divider' }}
        >
          {current?.message}
        </Alert>
      </Snackbar>
    </ToastContext.Provider>
  );
}

export function useToast(): ToastApi {
  const ctx = useContext(ToastContext);
  if (!ctx) throw new Error('useToast must be used inside ToastProvider');
  return ctx;
}
