export const normalizePhone = (phone) => {
  const digits = String(phone ?? '').replace(/[^\d]/g, '');
  if (digits.length === 10 && digits.startsWith('0')) {
    return `251${digits.slice(1)}`;
  }
  if (digits.length === 9 && digits.startsWith('9')) {
    return `251${digits}`;
  }
  return digits;
};

export const phoneToEmail = (phone) => `${normalizePhone(phone)}@dube.local`;

export const maskPhone = (phone) => {
  const digits = normalizePhone(phone);
  if (digits.length <= 4) return phone;
  const start = digits.slice(0, digits.length - 2);
  const end = digits.slice(-2);
  return `${start.slice(0, 4)}${'*'.repeat(Math.max(2, start.length - 4))}${end}`;
};
