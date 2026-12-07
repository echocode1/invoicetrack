export interface BusinessProfile {
  businessName: string;
  email: string | null;
  phone: string | null;
  address: string | null;
  logo: string | null;
  bankDetails: string | null;
  currency: string;
  invoicePrefix: string;
  nextNumber: number;
  defaultDueDays: number;
  defaultTaxBps: number;
  defaultNotes: string | null;
}
export type BusinessProfileInput = Omit<BusinessProfile, 'nextNumber'> & { nextNumber?: number };
export interface UpdateAccountInput {
  name: string;
}
export interface ChangePasswordInput {
  currentPassword: string;
  newPassword: string;
}
export interface DeleteAccountInput {
  password: string;
}
