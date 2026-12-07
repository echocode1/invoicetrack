export const queryKeys = {
  health: ['health'] as const,
  dbHealth: ['health', 'db'] as const,
  dashboard: ['dashboard'] as const,
  invoices: {
    all: ['invoices'] as const,
    list: (page: number, pageSize: number) => ['invoices', 'list', page, pageSize] as const,
  },
};
