export const queryKeys = {
  health: ['health'] as const,
  dbHealth: ['health', 'db'] as const,
  dashboard: ['dashboard'] as const,
  invoices: {
    all: ['invoices'] as const,
    list: (query: object) => ['invoices', 'list', query] as const,
    detail: (id: string) => ['invoices', 'detail', id] as const,
  },
  clients: {
    all: ['clients'] as const,
    list: (query: object) => ['clients', 'list', query] as const,
    detail: (id: string) => ['clients', 'detail', id] as const,
  },
  payments: {
    all: ['payments'] as const,
    list: (query: object) => ['payments', 'list', query] as const,
    summary: ['payments', 'summary'] as const,
  },
  settings: ['settings', 'profile'] as const,
  publicInvoice: (token: string) => ['public', 'invoice', token] as const,
};
