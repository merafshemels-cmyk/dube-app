const naira = new Intl.NumberFormat('en-ET', {
  minimumFractionDigits: 0,
  maximumFractionDigits: 2,
});

export function money(value: number): string {
  return `ETB ${naira.format(Number.isFinite(value) ? value : 0)}`;
}

export function dateLabel(value: string | null): string {
  if (!value) return '—';
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '—';
  return new Intl.DateTimeFormat('en-ET', {
    day: '2-digit',
    month: 'short',
    year: 'numeric',
  }).format(date);
}
