import { isoDay, money, toCsv } from './csv';

describe('toCsv', () => {
  it('quotes commas, quotes and new lines', () => {
    expect(toCsv([['a,b', 'say "hi"', 'x\ny']])).toBe('\uFEFF"a,b","say ""hi""","x\ny"\r\n');
  });

  it('keeps numbers and blanks plain', () => {
    expect(toCsv([[1, null, undefined, 'ok']])).toBe('\uFEFF1,,,ok\r\n');
  });

  it('defuses spreadsheet formulas', () => {
    expect(toCsv([['=SUM(A1)', '+1', '-2', '@x']])).toBe("\uFEFF'=SUM(A1),'+1,'-2,'@x\r\n");
  });

  it('formats money and dates', () => {
    expect(money(12_345_050)).toBe('123450.50');
    expect(isoDay(new Date('2026-12-07T23:00:00Z'))).toBe('2026-12-07');
    expect(isoDay(null)).toBe('');
  });
});
