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

export function formatPhoneForDisplay(phone: string): string {
  const digits = phone.replace(nonDigits, '');
  return digits ? `+${digits}` : phone;
}
