const pad = (value: number) => String(value).padStart(2, '0');

// Date inputs hold yyyy-mm-dd in local time
export function toInputDate(value: Date | string): string {
  const date = new Date(value);
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

// Noon keeps the calendar day the same in every timezone
export function fromInputDate(value: string): string {
  return new Date(`${value}T12:00:00`).toISOString();
}

export function addDays(value: Date | string, days: number): Date {
  const date = new Date(value);
  date.setDate(date.getDate() + days);
  return date;
}
