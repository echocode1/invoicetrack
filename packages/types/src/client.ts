export interface Client {
  id: string;
  name: string;
  email: string | null;
  phone: string | null;
  address: string | null;
  notes: string | null;
  createdAt: string;
}
export interface ClientWithBalance extends Client {
  invoiceCount: number;
  billed: number;
  paid: number;
  balance: number;
}
export interface ClientInput {
  name: string;
  email?: string;
  phone?: string;
  address?: string;
  notes?: string;
}
