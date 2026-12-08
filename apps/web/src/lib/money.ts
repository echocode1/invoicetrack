const symbols: Record<string, string> = { NGN: '₦', USD: '$', GBP: '£', EUR: '€' };

export const currencySymbol = (code: string) => symbols[code] ?? code;

export const CURRENCIES = ['NGN', 'USD', 'GBP', 'EUR'] as const;

// "1,200.5" to 120050 kobo, null when it is not a usable amount
export function parseNaira(text: string): number | null {
  const clean = text.replace(/[,\s]/g, '');
  if (!/^\d*\.?\d{0,2}$/.test(clean) || clean === '' || clean === '.') return null;
  return Math.round(Number(clean) * 100);
}

export function formatNairaInput(kobo: number): string {
  if (kobo === 0) return '';
  return (kobo / 100).toLocaleString('en-US', {
    minimumFractionDigits: kobo % 100 === 0 ? 0 : 2,
    maximumFractionDigits: 2,
  });
}
