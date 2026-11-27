const nonDigits = /[^\d+]/g;
const canonicalEthiopian = /^251[97]\d{8}$/;

/** Mirrors AuthService.normalizePhone in the Flutter app. */
export function normalizePhone(phone: string): string {
  let digits = phone.replace(nonDigits, '');
  if (digits.length > 12 && digits.startsWith('00')) digits = digits.slice(2);
  if (digits.length === 10 && digits.startsWith('0')) {
    return `251${digits.slice(1)}`;
  }
  if (digits.length === 9 && /^[97]/.test(digits)) return `251${digits}`;
  return digits;
}

export function isValidPhone(phone: string): boolean {
  return canonicalEthiopian.test(normalizePhone(phone));
}

export function toE164(phone: string): string {
  const normalized = normalizePhone(phone);
  return normalized ? `+${normalized}` : '';
}

/**
 * Mirrors `DubeFormat.phone`: `+251 91 234 5678` for Ethiopian numbers, with
 * the local `09…`/`9…` forms normalized first.
 */
export function formatPhoneForDisplay(phone: string): string {
  const normalized = normalizePhone(phone);
  if (!normalized) return '';
  if (normalized.startsWith('251') && normalized.length >= 12) {
    const body = normalized.slice(3);
    const chunks: string[] = [];
    for (let i = 0; i < body.length; i += 3) {
      chunks.push(body.slice(i, i + 3));
    }
    return `+251 ${chunks.join(' ')}`;
  }
  return `+${normalized}`;
}
