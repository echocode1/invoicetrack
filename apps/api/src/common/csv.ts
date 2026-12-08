type Cell = string | number | null | undefined;

// Spreadsheet apps run cells that start with these, so they get a leading quote
const FORMULA_START = /^[=+\-@\t\r]/;

function cell(value: Cell): string {
  if (value === null || value === undefined) return '';
  if (typeof value === 'number') return String(value);
  const text = FORMULA_START.test(value) ? `'${value}` : value;
  return /[",\n\r]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

// BOM first so Excel reads the file as UTF-8
export function toCsv(rows: Cell[][]): string {
  return `\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n`;
}

export const money = (kobo: number): string => (kobo / 100).toFixed(2);

export const isoDay = (date: Date | null): string => (date ? date.toISOString().slice(0, 10) : '');
