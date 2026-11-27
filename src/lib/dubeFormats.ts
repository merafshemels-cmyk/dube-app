/**
 * Formatting that mirrors Flutter's `DubeFormat` and
 * `EthiopianDate` helpers. Stored values remain Gregorian; only display
 * changes.
 */

const moneyFormatter = new Intl.NumberFormat('en-US', {
  minimumFractionDigits: 0,
  maximumFractionDigits: 2,
});
const preciseFormatter = new Intl.NumberFormat('en-US', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

export function money(value: number): string {
  const numeric = Number.isFinite(value) ? value : 0;
  const rounded = Math.round(numeric);
  const isWhole = Math.abs(numeric - rounded) < 0.005;
  return `ETB ${isWhole ? moneyFormatter.format(rounded) : preciseFormatter.format(numeric)}`;
}

export function plainMoney(value: number): string {
  return money(value).replace('ETB ', '');
}

export function number(value: number): string {
  return moneyFormatter.format(Number.isFinite(value) ? value : 0);
}

/** Reports and receipts use dollars with two fixed decimals. */
export function dollarMoney(value: number): string {
  return `$${preciseFormatter.format(Number.isFinite(value) ? value : 0)}`;
}

const ethiopianMonths = [
  'መስከረም',
  'ጥቅምት',
  'ኅዳር',
  'ታኅሣሥ',
  'ጥር',
  'የካቲት',
  'መጋቢት',
  'ሚያዝያ',
  'ግንቦት',
  'ሰኔ',
  'ሐምሌ',
  'ነሐሴ',
  'ጳጉሜን',
];

export function ethiopianDate(value: string | Date): string {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  const year = date.getFullYear();
  const month = date.getMonth() + 1;
  const day = date.getDate();

  const a = Math.floor((14 - month) / 12);
  const y = year + 4800 - a;
  const m = month + 12 * a - 3;
  const jdn =
    day +
    Math.floor((153 * m + 2) / 5) +
    365 * y +
    Math.floor(y / 4) -
    Math.floor(y / 100) +
    Math.floor(y / 400) -
    32045;

  const offset = jdn - 1723856;
  const r = offset % 1461;
  const n = (r % 365) + 365 * Math.floor(r / 1460);
  const ethiopianYear = 4 * Math.floor(offset / 1461) + Math.floor(r / 365) - Math.floor(r / 1460);
  const ethiopianMonth = Math.floor(n / 30) + 1;
  const ethiopianDay = (n % 30) + 1;
  return `${ethiopianMonths[ethiopianMonth - 1]} ${ethiopianDay}, ${ethiopianYear} ዓ.ም`;
}

export function timeLabel(value: string | Date): string {
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return date
    .toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit', hour12: true })
    .replace(/\u202f/g, ' ');
}

export function dateTime(value: string | Date): string {
  return `${ethiopianDate(value)} · ${timeLabel(value)}`;
}

export function relativeDate(value: string | Date | null): string {
  if (!value) return '—';
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  const now = new Date();
  const current = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const target = new Date(date.getFullYear(), date.getMonth(), date.getDate());
  const diff = Math.round((current.getTime() - target.getTime()) / 86400000);
  if (diff === 0) return 'Today';
  if (diff === 1) return 'Yesterday';
  return ethiopianDate(date);
}

export function phone(value: string): string {
  const digits = value.replace(/[^0-9]/g, '');
  if (!digits) return 'No phone';
  if (digits.startsWith('251') && digits.length >= 12) {
    const body = digits.slice(3);
    const chunks: string[] = [];
    for (let i = 0; i < body.length; i += 3) {
      chunks.push(body.slice(i, i + 3));
    }
    return `+251 ${chunks.join(' ')}`;
  }
  if (digits.length === 9 && digits.startsWith('9')) {
    return `+251 ${digits.slice(0, 3)} ${digits.slice(3, 6)} ${digits.slice(6)}`;
  }
  return `+${digits}`;
}

export function initials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean);
  if (!parts.length) return '?';
  if (parts.length === 1) return parts[0].charAt(0).toUpperCase();
  return `${parts[0].charAt(0)}${parts[parts.length - 1].charAt(0)}`.toUpperCase();
}

export function isPendingSync(status?: string | null): boolean {
  return Boolean(status) && status !== 'synced';
}

/** Mirrors `CustomerStatementBuilder.estimate`. */
export function smsEstimate(text: string): { length: number; isLong: boolean } {
  const gsm7Basic = new Set([
    0x40, 0xa3, 0x24, 0xa5, 0xe8, 0xe9, 0xf9, 0xec, 0xf2, 0xc7,
    0x0a, 0xd8, 0xf8, 0x0d, 0xc5, 0xe5, 0x0394, 0x5f, 0x03a6, 0x0393,
    0x039b, 0x03a9, 0x03a0, 0x03a8, 0x03a3, 0x0398, 0x039e, 0xc6,
    0xe6, 0xdf, 0xc9, 0x20, 0x21, 0x22, 0x23, 0xa4, 0x25, 0x26,
    0x27, 0x28, 0x29, 0x2a, 0x2b, 0x2c, 0x2d, 0x2e, 0x2f,
    0x3a, 0x3b, 0x3c, 0x3d, 0x3e, 0x3f, 0xa1, 0xc4, 0xd6, 0xd1,
    0xdc, 0xa7, 0xbf, 0xe4, 0xf6, 0xf1, 0xfc, 0xe0,
  ]);
  for (let code = 0x30; code <= 0x39; code++) gsm7Basic.add(code);
  for (let code = 0x41; code <= 0x5a; code++) gsm7Basic.add(code);
  for (let code = 0x61; code <= 0x7a; code++) gsm7Basic.add(code);
  const gsm7Ext = new Set([0x5e, 0x7b, 0x7d, 0x5c, 0x5b, 0x7e, 0x5d, 0x7c, 0x20ac]);

  let length = 0;
  for (const unit of text) {
    const code = unit.codePointAt(0) ?? 0;
    if (gsm7Basic.has(code)) {
      length += 1;
    } else if (gsm7Ext.has(code)) {
      length += 2;
    } else {
      return { length: text.length, isLong: text.length > 70 };
    }
  }
  return { length, isLong: length > 160 };
}
