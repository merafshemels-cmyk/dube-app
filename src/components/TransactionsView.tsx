import { useEffect, useMemo, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr, relativeDate } from '../lib/dubeAppStrings';
import { money, isPendingSync } from '../lib/format';
import type { Shop, Ledger, Customer } from '../lib/dubeData';
import { deleteSale } from '../lib/dubeData';

type Tab = 'all' | 'credit' | 'payments';
type SaleRow = Ledger['sales'][number];
type PaymentRow = Ledger['payments'][number];
type Entry =
  | { kind: 'sale'; id: string; created_at: string; row: SaleRow }
  | { kind: 'payment'; id: string; created_at: string; row: PaymentRow };

export function TransactionsView({shop, ledger, customers, lang, loading, error, onGiveCredit, onRecordPayment, onReload}: {shop: Shop; ledger: Ledger; customers: Customer[]; lang: DubeLang; loading?: boolean; error?: string; onGiveCredit: () => void; onRecordPayment: () => void; onReload: () => void}) {
  const [tab, setTab] = useState<Tab>('all');
  const [query, setQuery] = useState('');
  const [pendingDelete, setPendingDelete] = useState<SaleRow | null>(null);
  const [notice, setNotice] = useState('');

  useEffect(() => {
    if (!notice) return;
    const timer = window.setTimeout(() => setNotice(''), 3200);
    return () => window.clearTimeout(timer);
  }, [notice]);

  // Customers are grouped by phone, so use them to label any ledger row that
  // was saved without a name (the Flutter app falls back to its customer list).
  const nameByPhone = useMemo(() => {
    const map = new Map<string, string>();
    for (const customer of customers) {
      if (customer.phone.trim()) map.set(customer.phone.trim(), customer.name);
    }
    return map;
  }, [customers]);

  function customerLabel(name: string, phone: string): string {
    const trimmed = name.trim();
    if (trimmed) return trimmed;
    return nameByPhone.get(phone.trim()) ?? tr(lang, 'customerTitle');
  }

  const q = query.trim().toLowerCase();
  const sales = [...ledger.sales]
    .filter(
      (sale) =>
        !q ||
        sale.product_name.toLowerCase().includes(q) ||
        customerLabel(sale.customer_name, sale.customer_phone).toLowerCase().includes(q),
    )
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  const payments = [...ledger.payments]
    .filter(
      (payment) =>
        !q || customerLabel(payment.customer_name, payment.customer_phone).toLowerCase().includes(q),
    )
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  const entries: Entry[] = [
    ...sales.map((row): Entry => ({ kind: 'sale', id: row.id, created_at: row.created_at, row })),
    ...payments.map((row): Entry => ({ kind: 'payment', id: row.id, created_at: row.created_at, row })),
  ].sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));

  async function confirmDelete() {
    if (!pendingDelete) return;
    const sale = pendingDelete;
    setPendingDelete(null);
    try {
      await deleteSale(sale.id);
      setNotice(tr(lang, 'saleDeleted'));
      onReload();
    } catch {
      setNotice(tr(lang, 'couldntDeleteSale'));
    }
  }

  const header = (
    <header className="dube-view-header">
      <div>
        <p className="dube-view-subtitle">{shop.shop_name}</p>
        <h1 className="dube-view-title">{tr(lang, 'transactionsTitle')}</h1>
      </div>
      <div className="dube-view-actions">
        <button type="button" className="dube-secondary" onClick={onGiveCredit}>
          {tr(lang, 'giveCredit')}
        </button>
        <button type="button" className="dube-primary" onClick={onRecordPayment}>
          {tr(lang, 'recordPayment')}
        </button>
      </div>
    </header>
  );

  return (
    <div className="dube-view">
      {header}

      <div className="dube-view-controls">
        <input
          className="dube-search"
          type="search"
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          placeholder={tr(lang, 'searchTransactions')}
          aria-label={tr(lang, 'searchTransactions')}
        />
        <div className="dube-segmented" role="group" aria-label={tr(lang, 'transactionsTitle')}>
          <button
            type="button"
            className={`dube-segment ${tab === 'all' ? 'dube-segment-selected' : ''}`}
            aria-pressed={tab === 'all'}
            onClick={() => setTab('all')}
          >
            {tr(lang, 'allTab')} · {ledger.sales.length + ledger.payments.length}
          </button>
          <button
            type="button"
            className={`dube-segment ${tab === 'credit' ? 'dube-segment-selected' : ''}`}
            aria-pressed={tab === 'credit'}
            onClick={() => setTab('credit')}
          >
            {tr(lang, 'credit')} · {ledger.sales.length}
          </button>
          <button
            type="button"
            className={`dube-segment ${tab === 'payments' ? 'dube-segment-selected' : ''}`}
            aria-pressed={tab === 'payments'}
            onClick={() => setTab('payments')}
          >
            {tr(lang, 'payments')} · {ledger.payments.length}
          </button>
        </div>
      </div>

      {notice && <p className="dube-notice" role="status">{notice}</p>}

      {loading ? (
        <div className="dube-skeleton-list" aria-hidden="true">
          {[0, 1, 2, 3, 4].map((item) => (
            <div className="dube-skeleton-row" key={item}>
              <span className="dube-skeleton dube-skeleton-icon" />
              <span className="dube-skeleton-lines">
                <span className="dube-skeleton dube-skeleton-line" />
                <span className="dube-skeleton dube-skeleton-line dube-skeleton-line-short" />
              </span>
              <span className="dube-skeleton dube-skeleton-amount" />
            </div>
          ))}
        </div>
      ) : error ? (
        <div className="dube-error-state" role="alert">
          <p>{tr(lang, 'couldntLoadTransactions')}</p>
          <button type="button" className="dube-secondary" onClick={onReload}>
            {tr(lang, 'tryAgain')}
          </button>
        </div>
      ) : tab === 'credit' ? (
        sales.length ? (
          <div className="dube-ledger-list">
            {sales.map((sale) => (
              <CreditRow
                key={sale.id}
                sale={sale}
                label={customerLabel(sale.customer_name, sale.customer_phone)}
                lang={lang}
                onDelete={() => setPendingDelete(sale)}
              />
            ))}
          </div>
        ) : (
          <EmptyState
            title={tr(lang, q ? 'noMatchingSales' : 'noCreditSalesYet')}
            message={tr(lang, q ? 'tryDifferentSearch' : 'giveCreditToStart')}
          />
        )
      ) : tab === 'payments' ? (
        payments.length ? (
          <div className="dube-ledger-list">
            {payments.map((payment) => (
              <PaymentRow
                key={payment.id}
                payment={payment}
                label={customerLabel(payment.customer_name, payment.customer_phone)}
                lang={lang}
              />
            ))}
          </div>
        ) : (
          <EmptyState
            title={tr(lang, q ? 'noMatchingPayments' : 'noPaymentsYet')}
            message={tr(lang, q ? 'tryDifferentSearch' : 'paymentsAppearHere')}
          />
        )
      ) : entries.length ? (
        <div className="dube-ledger-list">
          {entries.map((entry) =>
            entry.kind === 'sale' ? (
              <CreditRow
                key={`sale-${entry.id}`}
                sale={entry.row}
                label={customerLabel(entry.row.customer_name, entry.row.customer_phone)}
                lang={lang}
                onDelete={() => setPendingDelete(entry.row)}
              />
            ) : (
              <PaymentRow
                key={`payment-${entry.id}`}
                payment={entry.row}
                label={customerLabel(entry.row.customer_name, entry.row.customer_phone)}
                lang={lang}
              />
            ),
          )}
        </div>
      ) : (
        <EmptyState
          title={tr(lang, 'nothingHereYet')}
          message={q ? tr(lang, 'noResultsFor', { query: query.trim() }) : tr(lang, 'creditAndPaymentsAppear')}
        />
      )}

      {pendingDelete && (
        <div
          className="dube-dialog-backdrop"
          role="presentation"
          onClick={() => setPendingDelete(null)}
        >
          <div
            className="dube-dialog"
            role="alertdialog"
            aria-modal="true"
            aria-labelledby="dube-delete-sale-title"
            onClick={(event) => event.stopPropagation()}
          >
            <h2 id="dube-delete-sale-title">{tr(lang, 'deleteThisSale')}</h2>
            <p>
              {tr(lang, 'deleteSaleBody', {
                product: pendingDelete.product_name,
                customer: customerLabel(pendingDelete.customer_name, pendingDelete.customer_phone),
                amount: money(Number(pendingDelete.total_price || 0)),
              })}
            </p>
            <div className="dube-dialog-actions">
              <button
                type="button"
                className="dube-secondary"
                onClick={() => setPendingDelete(null)}
              >
                {tr(lang, 'cancel')}
              </button>
              <button type="button" className="dube-danger" onClick={() => void confirmDelete()}>
                {tr(lang, 'delete')}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function EmptyState({ title, message }: { title: string; message: string }) {
  return (
    <div className="dube-empty-state">
      <strong className="dube-empty-title">{title}</strong>
      <p className="dube-empty-message">{message}</p>
    </div>
  );
}

function CreditRow({
  sale,
  label,
  lang,
  onDelete,
}: {
  sale: SaleRow;
  label: string;
  lang: DubeLang;
  onDelete: () => void;
}) {
  const paid = sale.payment_status === 'paid';
  return (
    <article className="dube-ledger-row">
      <span className="dube-row-icon dube-row-icon-credit" aria-hidden="true">↗</span>
      <div className="dube-ledger-copy">
        <strong className="dube-row-title">
          {sale.product_name}
          {isPendingSync(sale.sync_status) && (
            <span className="dube-tag dube-tag--pending">{tr(lang, 'pending')}</span>
          )}
        </strong>
        <span className="dube-row-meta">
          {label} · {relativeDate(lang, sale.created_at)}
        </span>
      </div>
      <button
        type="button"
        className="dube-icon-button"
        aria-label={tr(lang, 'deleteThisSaleTooltip')}
        title={tr(lang, 'deleteThisSaleTooltip')}
        onClick={onDelete}
      >
        ×
      </button>
      <div className="dube-row-trailing">
        <strong className="dube-row-amount">{money(Number(sale.total_price || 0))}</strong>
        <span className={`dube-chip ${paid ? 'dube-chip-paid' : 'dube-chip-unpaid'}`}>
          {tr(lang, paid ? 'paid' : 'unpaid')}
        </span>
      </div>
    </article>
  );
}

function PaymentRow({ payment, label, lang }: { payment: PaymentRow; label: string; lang: DubeLang }) {
  return (
    <article className="dube-ledger-row">
      <span className="dube-row-icon dube-row-icon-payment" aria-hidden="true">↙</span>
      <div className="dube-ledger-copy">
        <strong className="dube-row-title">
          {label}
          {isPendingSync(payment.sync_status) && (
            <span className="dube-tag dube-tag--pending">{tr(lang, 'pending')}</span>
          )}
        </strong>
        <span className="dube-row-meta">
          {relativeDate(lang, payment.created_at)} ·{' '}
          {tr(lang, payment.payment_method === 'cash' ? 'cash' : 'other')}
        </span>
      </div>
      <strong className="dube-row-amount dube-row-amount-payment">
        {money(Number(payment.amount || 0))}
      </strong>
    </article>
  );
}
