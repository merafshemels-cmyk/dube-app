/**
 * Public display helpers for the React app. The implementations mirror the
 * Flutter `DubeFormat` / `EthiopianDate` helpers so the two apps render the
 * same amounts and dates.
 */
export {
  money,
  plainMoney,
  number,
  dollarMoney,
  ethiopianDate,
  timeLabel,
  dateTime,
  isPendingSync,
  smsEstimate,
} from './dubeFormats';

import { ethiopianDate } from './dubeFormats';

export function dateLabel(value: string | null): string {
  if (!value) return '—';
  return ethiopianDate(value);
}
