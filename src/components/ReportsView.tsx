import { useMemo, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { dollarMoney, isPendingSync } from '../lib/dubeFormats';
import type { Customer, Ledger } from '../lib/dubeData';

type Period = 'today' | 'last7Days' | 'thisMonth';

const PERIODS: Array<{ value: Period; label: string }> = [
  { value: 'today', label: 'today' },
  { value: 'last7Days', label: 'last7Days' },
  { value: 'thisMonth', label: 'thisMonth' },
];

function periodStart(period: Period, today: Date): Date {
  if (period === 'thisMonth') {
    return new Date(today.getFullYear(), today.getMonth(), 1);
  }
  const start = new Date(today);
  if (period === 'last7Days') start.setDate(start.getDate() - 6);
  return start;
}

function periodEnd(period: Period, today: Date): Date {
  if (period === 'thisMonth') {
    return new Date(today.getFullYear(), today.getMonth() + 1, 1);
  }
  const end = new Date(today);
  end.setDate(end.getDate() + 1);
  return end;
}

function datePart(date: Date): string {
  const pad = (value: number) => String(value).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export function ReportsView({
  ledger,
  customers,
  lang,
}: {
  ledger: Ledger;
  customers: Customer[];
  lang: DubeLang;
}) {
  const [period, setPeriod] = useState<Period>('today');

  const report = useMemo(() => {
    const today = new Date();
    const start = periodStart(period, today);
    const end = periodEnd(period, today);

    const inPeriod = (createdAt: string): boolean => {
      const date = new Date(createdAt);
      return date >= start && date < end;
    };
    const sum = (values: number[]): number =>
      values.reduce(
        (total, value) => total + (Number.isFinite(value) ? value : 0),
        0,
      );

    const sales = ledger.sales.filter((sale) => inPeriod(sale.created_at));
    const payments = ledger.payments.filter((payment) =>
      inPeriod(payment.created_at),
    );
    const lastDay = new Date(end.getTime() - 1);

    return {
      rangeLabel: `${datePart(start)} – ${datePart(lastDay)}`,
      creditTotal: sum(sales.map((sale) => Number(sale.total_price ?? 0))),
      creditCount: sales.length,
      paymentTotal: sum(payments.map((payment) => Number(payment.amount ?? 0))),
      paymentCount: payments.length,
      outstanding: Math.max(
        0,
        sum(ledger.sales.map((sale) => Number(sale.total_price ?? 0))) -
          sum(ledger.payments.map((payment) => Number(payment.amount ?? 0))),
      ),
      customersOwing: customers.filter((customer) => customer.balance > 0)
        .length,
      // Flutter counts local-only credit sales in this period, not payments.
      pendingCount: sales.filter((sale) => isPendingSync(sale.sync_status)).length,
    };
  }, [ledger, customers, period]);

  return (
    <div className="dube-view dube-reports">
      <h1 className="dube-view-title">{tr(lang, 'reportsTitle')}</h1>

      <div
        className="dube-report-periods"
        role="group"
        aria-label={tr(lang, 'reportsTitle')}
      >
        {PERIODS.map(({ value, label }) => (
          <button
            key={value}
            type="button"
            className={`dube-period-button ${
              period === value ? 'dube-period-button-active' : ''
            }`}
            aria-pressed={period === value}
            onClick={() => setPeriod(value)}
          >
            {tr(lang, label)}
          </button>
        ))}
      </div>

      <p className="dube-report-range">{report.rangeLabel}</p>

      <div className="dube-report-grid">
        <ReportCard
          kind="store"
          label={tr(lang, 'creditSales')}
          value={dollarMoney(report.creditTotal)}
          sub={tr(lang, 'salesCount', { count: report.creditCount })}
        />
        <ReportCard
          kind="payments"
          label={tr(lang, 'paymentsReceived')}
          value={dollarMoney(report.paymentTotal)}
          sub={tr(lang, 'paymentsCount', { count: report.paymentCount })}
        />
        <ReportCard
          kind="wallet"
          label={tr(lang, 'outstandingLabel')}
          value={dollarMoney(report.outstanding)}
          sub={tr(lang, 'allTime')}
        />
        <ReportCard
          kind="people"
          label={tr(lang, 'customersOwing')}
          value={String(report.customersOwing)}
          sub={tr(lang, 'customersOwingSub')}
        />
      </div>

      {report.pendingCount > 0 && (
        <div className="dube-pending-banner" role="status">
          {tr(lang, 'pendingInPeriod', { count: report.pendingCount })}
        </div>
      )}
    </div>
  );
}

const ICONS: Record<string, string> = {
  store: 'M4 5h16l1 4H3l1-4Zm0 4v11h16V9H4Zm3 4h4v7H7v-7Z',
  payments: 'M3 7h15l-3-3 1.5-1.5L22 8l-5.5 5.5L15 12l3-3H3V7Zm18 8H6l3 3-1.5 1.5L2 15l5.5-5.5L9 11l-3 3h15v1Z',
  wallet: 'M4 6h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4V6Zm10 6h6v4h-6a2 2 0 1 1 0-4Z',
  people: 'M8 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8Zm8 0a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM2 20a6 6 0 0 1 12 0H2Zm14-1h6a4 4 0 0 0-6-3.4',
};

function ReportCard({
  kind,
  label,
  value,
  sub,
}: {
  kind: string;
  label: string;
  value: string;
  sub: string;
}) {
  return (
    <article className="dube-report-card">
      <span className="dube-report-label">
        <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
          <path fill="currentColor" d={ICONS[kind]} />
        </svg>
        {label}
      </span>
      <strong className="dube-report-value">{value}</strong>
      <span className="dube-report-sub">{sub}</span>
    </article>
  );
}
