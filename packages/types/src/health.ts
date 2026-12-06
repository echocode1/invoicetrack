export interface HealthStatus {
  message: string;
  status: 'ok';
  timestamp: string;
}

export interface DbHealthStatus {
  status: 'ok';
  database: 'connected';
  latencyMs: number;
}
