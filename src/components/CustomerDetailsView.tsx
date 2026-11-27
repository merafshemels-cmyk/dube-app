import { useMemo, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import {
  dateTime as flutterDateTime,
  ethiopianDate,
  isPendingSync,
  money,
  number as formatNumber,
  plainMoney,
  smsEstimate,
  timeLabel,
} from '../lib/dubeFormats';
import type { Shop, Sale, Payment, Customer } from '../lib/dubeData';
import {
  deleteCustomerRecords,
  deleteSale,
  setSalePaid,
  updateSale,
} from '../lib/dubeData';
import { formatPhoneForDisplay, normalizePhone } from '../lib/phone';
import { DubeAvatar } from './DubeAvatar';

type Props = {
  shop: Shop;
  customer: Customer;
  lang: DubeLang;
  onClose: () => void;
  onGiveCredit: (preselect: { name: string; phone: string }) => void;
  onRecordPayment: (preselect: { name: string; phone: string }) => void;
  onChanged: () => void;
};

type LedgerEntry = {
  id: string;
  kind: 'sale' | 'payment';
  createdAt: string;
  amount: number;
  balance: number;
  sale?: Sale;
  payment?: Payment;
};

type Sheet =
  | { kind: 'actions'; sale: Sale }
  | { kind: 'edit'; sale: Sale }
  | { kind: 'send' }
  | { kind: 'review'; text: string; phone: string; isLong: boolean };

type Confirm = { kind: 'deleteCustomer' } | { kind: 'clearCredit'; unpaid: Sale[] };

type EditForm = { product: string; quantity: string; price: string };

/** Mirrors `CustomerStatementBuilder`: Ethiopian date + time, English labels. */
function statementDateTime(value: string): string {
  return `${ethiopianDate(value)} ${timeLabel(value)}`;
}

function statementText(
  kind: 'balanceSummary' | 'fullStatement',
  shop: Shop,
  customer: Customer,
): string {
  const identity = [
    shop.shop_name.trim() ? `Shop: ${shop.shop_name.trim()}` : '',
    customer.name.trim() ? `Customer: ${customer.name.trim()}` : '',
    `Date: ${statementDateTime(new Date().toISOString())}`,
  ]
    .filter(Boolean)
    .join('\n');
  const totals = [
    `Total credit: ${money(customer.totalSales)}`,
    `Total payments: ${money(customer.totalPaid)}`,
    `Outstanding balance: ${money(customer.balance)}`,
  ];

  if (kind === 'balanceSummary') {
    return ['DUBE - Balance Summary', identity, '', ...totals].join('\n');
  }

  const sales = customer.sales.map((sale) => {
    const product = sale.product_name.trim();
    return [
      statementDateTime(sale.created_at),
      ...(product ? [product] : []),
      `${formatNumber(sale.quantity)} x ${formatNumber(sale.unit_price)} = ${money(sale.total_price)}`,
    ].join(' ');
  });
  const payments = customer.payments.map((payment) => {
    const method = payment.payment_method === 'cash' ? 'CASH' : 'OTHER';
    const note = payment.notes?.trim();
    return [
      statementDateTime(payment.created_at),
      money(payment.amount),
      method,
      ...(note ? [`- ${note}`] : []),
    ].join(' ');
  });

  return [
    'DUBE - Full Statement',
    identity,
    ...(sales.length ? ['', 'SALES', ...sales] : []),
    ...(payments.length ? ['', 'PAYMENTS', ...payments] : []),
    '',
    ...totals,
  ].join('\n');
}

export function CustomerDetailsView({
  shop,
  customer,
  lang,
  onClose,
  onGiveCredit,
  onRecordPayment,
  onChanged,
}: Props) {
  const [sheet, setSheet] = useState<Sheet | null>(null);
  const [confirm, setConfirm] = useState<Confirm | null>(null);
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [edit, setEdit] = useState<EditForm>({ product: '', quantity: '', price: '' });
  const [formError, setFormError] = useState('');

  const ledger = useMemo<LedgerEntry[]>(() => {
    const combined: Array<Omit<LedgerEntry, 'balance'>> = [
      ...customer.sales.map((sale) => ({
        id: sale.id,
        kind: 'sale' as const,
        createdAt: sale.created_at,
        amount: Number(sale.total_price || 0),
        sale,
      })),
      ...customer.payments.map((payment) => ({
        id: payment.id,
        kind: 'payment' as const,
        createdAt: payment.created_at,
        amount: Number(payment.amount || 0),
        payment,
      })),
    ].sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));

    let running = 0;
    return combined.map((entry) => {
      running += entry.kind === 'payment' ? -entry.amount : entry.amount;
      return { ...entry, balance: Math.max(0, running) };
    });
  }, [customer.sales, customer.payments]);

  function openEdit(sale: Sale) {
    setEdit({
      product: sale.product_name,
      quantity: String(sale.quantity),
      price: String(sale.unit_price),
    });
    setFormError('');
    setSheet({ kind: 'edit', sale });
  }

  async function togglePaid(sale: Sale) {
    const wasPaid = sale.payment_status === 'paid';
    try {
      await setSalePaid(sale.id, !wasPaid);
      setSheet(null);
      setNotice(tr(lang, wasPaid ? 'markedAsUnpaid' : 'markedAsPaid'));
      onChanged();
    } catch {
      setNotice(tr(lang, 'couldntUpdateSale'));
    }
  }

  async function removeSale(sale: Sale) {
    try {
      await deleteSale(sale.id);
      setSheet(null);
      setNotice(tr(lang, 'saleDeleted'));
      onChanged();
    } catch {
      setNotice(tr(lang, 'couldntDeleteSale'));
    }
  }

  async function saveEdit(sale: Sale) {
    setFormError('');
    const product = edit.product.trim();
    const quantity = Number(edit.quantity.replace(/,/g, ''));
    const unitPrice = Number(edit.price.replace(/,/g, ''));
    if (!product) {
      setFormError(tr(lang, 'errEnterProductName'));
      return;
    }
    if (!Number.isFinite(quantity) || quantity <= 0) {
      setFormError(tr(lang, 'errEnterQuantity'));
      return;
    }
    if (!Number.isFinite(unitPrice) || unitPrice <= 0) {
      setFormError(tr(lang, 'errEnterPrice'));
      return;
    }
    try {
      await updateSale(sale.id, {
        product_name: product,
        quantity,
        unit_price: unitPrice,
      });
      setSheet(null);
      setNotice(tr(lang, 'savedLocally'));
      onChanged();
    } catch {
      setFormError(tr(lang, 'couldntUpdateSale'));
    }
  }

  function askClearCredit() {
    const unpaid = customer.sales.filter((sale) => sale.payment_status !== 'paid');
    if (!unpaid.length) {
      setNotice(tr(lang, 'noOpenCredit'));
      return;
    }
    setConfirm({ kind: 'clearCredit', unpaid });
  }

  async function clearCredit(unpaid: Sale[]) {
    setBusy(true);
    let cleared = 0;
    let failed = 0;
    try {
      for (const sale of unpaid) {
        try {
          await setSalePaid(sale.id, true);
          cleared += 1;
        } catch {
          failed += 1;
        }
      }
      setConfirm(null);
      setNotice(
        failed > 0
          ? tr(lang, 'couldntClearSome', { failed, cleared })
          : tr(lang, 'creditCleared', { count: cleared }),
      );
      onChanged();
    } catch {
      setNotice(tr(lang, 'couldntClearCredit'));
    } finally {
      setBusy(false);
    }
  }

  async function removeCustomer() {
    setBusy(true);
    try {
      await deleteCustomerRecords(customer);
      setConfirm(null);
      onChanged();
      onClose();
    } catch {
      setConfirm(null);
      setNotice(tr(lang, 'couldntDeleteCustomer'));
    } finally {
      setBusy(false);
    }
  }

  function chooseStatement(kind: 'balanceSummary' | 'fullStatement') {
    const text = statementText(kind, shop, customer);
    const recipient = normalizePhone(customer.phone);
    if (recipient.length < 7) {
      setSheet(null);
      setNotice(tr(lang, 'noValidPhone'));
      return;
    }
    setSheet({
      kind: 'review',
      text,
      phone: recipient,
      isLong: smsEstimate(text).isLong,
    });
  }

  function sendSms(phone: string, text: string) {
    try {
      window.location.href = `sms:${phone}?body=${encodeURIComponent(text)}`;
      setSheet(null);
    } catch {
      setNotice(tr(lang, 'couldntOpenMessaging'));
    }
  }

  const preselect = { name: customer.name, phone: customer.phone };
  const hasBalance = customer.balance > 0;

  return (
    <div className="dube-detail">
      <header className="dube-detail-header">
        <button
          className="dube-icon-button"
          type="button"
          onClick={onClose}
          aria-label={tr(lang, 'cancel')}
          title={tr(lang, 'cancel')}
        >
          ×
        </button>
        <h1 className="dube-detail-title">{tr(lang, 'customerTitle')}</h1>
        <button
          className="dube-button dube-button-quiet"
          type="button"
          disabled={busy}
          onClick={askClearCredit}
        >
          {tr(lang, 'clearCredit')}
        </button>
      </header>

      {notice && (
        <div className="dube-notice" role="status">
          {notice}
        </div>
      )}

      <div className="dube-detail-content">
        <section className="dube-hero-card">
          <DubeAvatar name={customer.name} size={44} />
          <div className="dube-hero-info">
            <div className="dube-hero-name">{customer.name}</div>
            <div className="dube-hero-phone">
              {customer.phone ? formatPhoneForDisplay(customer.phone) : tr(lang, 'noPhone')}
            </div>
          </div>
          <button
            className="dube-icon-button"
            type="button"
            disabled={busy}
            onClick={() => setConfirm({ kind: 'deleteCustomer' })}
            aria-label={tr(lang, 'deleteCustomerTooltip')}
            title={tr(lang, 'deleteCustomerTooltip')}
          >
            ✕
          </button>
        </section>

        <section className="dube-balance-card">
          <div className="dube-balance-header">
            <span>{tr(lang, 'outstandingBalance')}</span>
          </div>
          <strong className="dube-balance-amount">{money(customer.balance)}</strong>
          <span className="dube-balance-subtitle">
            {tr(lang, hasBalance ? 'openBalanceToCollect' : 'noOpenBalance')}
          </span>
          <div className="dube-balance-stats">
            <div className="dube-stat">
              <strong>{plainMoney(customer.totalSales)}</strong>
              <span>{tr(lang, 'totalSales')}</span>
            </div>
            <div className="dube-stat">
              <strong>{plainMoney(customer.totalPaid)}</strong>
              <span>{tr(lang, 'totalPaid')}</span>
            </div>
          </div>
        </section>

        <div className="dube-actions">
          <button
            className="dube-button dube-button-primary"
            type="button"
            onClick={() => onGiveCredit(preselect)}
          >
            {tr(lang, 'giveCredit')}
          </button>
          <button
            className="dube-button dube-button-secondary"
            type="button"
            onClick={() => onRecordPayment(preselect)}
          >
            {tr(lang, 'recordPaymentTitle')}
          </button>
          <button
            className="dube-button dube-button-secondary"
            type="button"
            onClick={() => setSheet({ kind: 'send' })}
          >
            {tr(lang, 'sendToCustomer')}
          </button>
        </div>

        <div className="dube-mini-stats">
          <div className="dube-mini-stat">
            <span>{tr(lang, 'sales')}</span>
            <strong>{customer.sales.length}</strong>
          </div>
          <div className="dube-mini-stat">
            <span>{tr(lang, 'payments')}</span>
            <strong>{customer.payments.length}</strong>
          </div>
        </div>

        <h2 className="dube-section-title">{tr(lang, 'ledger')}</h2>
        {ledger.length === 0 ? (
          <div className="dube-empty">
            <div className="dube-empty-title">{tr(lang, 'noRecordsYet')}</div>
            <div className="dube-empty-message">{tr(lang, 'noRecordsMessage')}</div>
          </div>
        ) : (
          <div className="dube-ledger">
            {ledger.map((entry) => {
              const sale = entry.sale;
              const payment = entry.payment;
              const title = payment
                ? tr(lang, 'paymentReceived')
                : sale?.product_name?.trim() || tr(lang, 'creditSale');
              const subtitle = payment
                ? `${tr(lang, payment.payment_method === 'cash' ? 'cash' : 'other').toUpperCase()} · ${flutterDateTime(entry.createdAt)}`
                : `${formatNumber(sale?.quantity ?? 0)} × ${money(sale?.unit_price ?? 0)} · ${ethiopianDate(entry.createdAt)}`;
              const amountText = `${payment ? '+' : ''}${money(entry.amount)}`;
              const balanceText = tr(lang, 'balanceShort', {
                amount: plainMoney(entry.balance),
              });
              const pending =
                isPendingSync(sale?.sync_status) || isPendingSync(payment?.sync_status);

              return sale ? (
                <button
                  className="dube-ledger-row"
                  type="button"
                  key={entry.id}
                  onClick={() => setSheet({ kind: 'actions', sale })}
                >
                  <span className="dube-ledger-icon" aria-hidden="true">
                    ↗
                  </span>
                  <span className="dube-ledger-body">
                    <span className="dube-ledger-title">{title}</span>
                    <span className="dube-ledger-subtitle">{subtitle}</span>
                  </span>
                  <span className="dube-ledger-amount">
                    {amountText}
                    {pending && <span className="dube-sync-tag">{tr(lang, 'pending')}</span>}
                    <span className="dube-ledger-balance">{balanceText}</span>
                  </span>
                </button>
              ) : (
                <div className="dube-ledger-row" key={entry.id}>
                  <span className="dube-ledger-icon" aria-hidden="true">
                    ↓
                  </span>
                  <span className="dube-ledger-body">
                    <span className="dube-ledger-title">{title}</span>
                    <span className="dube-ledger-subtitle">{subtitle}</span>
                  </span>
                  <span className="dube-ledger-amount">
                    {amountText}
                    {pending && <span className="dube-sync-tag">{tr(lang, 'pending')}</span>}
                    <span className="dube-ledger-balance">{balanceText}</span>
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {sheet && sheet.kind === 'actions' && (
        <div className="dube-sheet-backdrop" onMouseDown={() => setSheet(null)}>
          <div
            className="dube-sheet"
            role="dialog"
            aria-modal="true"
            aria-label={sheet.sale.product_name}
            onMouseDown={(event) => event.stopPropagation()}
          >
            <div className="dube-sheet-handle" />
            <h2 className="dube-sheet-title">{sheet.sale.product_name}</h2>
            <p className="dube-sheet-subtitle">{money(sheet.sale.total_price)}</p>
            <button
              className="dube-sheet-action"
              type="button"
              onClick={() => void togglePaid(sheet.sale)}
            >
              <span className="dube-sheet-action-title">
                {tr(
                  lang,
                  sheet.sale.payment_status === 'paid' ? 'markAsUnpaid' : 'markAsPaid',
                )}
              </span>
              <span className="dube-sheet-action-sub">
                {tr(
                  lang,
                  sheet.sale.payment_status === 'paid' ? 'markUnpaidSub' : 'markPaidSub',
                )}
              </span>
            </button>
            <button className="dube-sheet-action" type="button" onClick={() => openEdit(sheet.sale)}>
              <span className="dube-sheet-action-title">{tr(lang, 'editSale')}</span>
              <span className="dube-sheet-action-sub">{tr(lang, 'editSaleSub')}</span>
            </button>
            <button
              className="dube-sheet-action dube-button-danger"
              type="button"
              onClick={() => void removeSale(sheet.sale)}
            >
              <span className="dube-sheet-action-title">{tr(lang, 'deleteSale')}</span>
              <span className="dube-sheet-action-sub">{tr(lang, 'deleteSaleSub')}</span>
            </button>
            <div className="dube-sheet-actions">
              <button
                className="dube-button dube-button-quiet"
                type="button"
                onClick={() => setSheet(null)}
              >
                {tr(lang, 'cancel')}
              </button>
            </div>
          </div>
        </div>
      )}

      {sheet && sheet.kind === 'edit' && (
        <div className="dube-sheet-backdrop" onMouseDown={() => setSheet(null)}>
          <form
            className="dube-sheet"
            role="dialog"
            aria-modal="true"
            aria-label={tr(lang, 'editSale')}
            onMouseDown={(event) => event.stopPropagation()}
            onSubmit={(event) => {
              event.preventDefault();
              void saveEdit(sheet.sale);
            }}
          >
            <div className="dube-sheet-handle" />
            <h2 className="dube-sheet-title">{tr(lang, 'editSale')}</h2>
            <label className="dube-field">
              <span>{tr(lang, 'product')}</span>
              <input
                className="dube-input"
                value={edit.product}
                onChange={(event) => setEdit({ ...edit, product: event.target.value })}
              />
            </label>
            <div className="dube-field-row">
              <label className="dube-field">
                <span>{tr(lang, 'quantity')}</span>
                <input
                  className="dube-input"
                  type="number"
                  min="0"
                  step="any"
                  value={edit.quantity}
                  onChange={(event) => setEdit({ ...edit, quantity: event.target.value })}
                />
              </label>
              <label className="dube-field">
                <span>{tr(lang, 'unitPriceEtb')}</span>
                <input
                  className="dube-input"
                  type="number"
                  min="0"
                  step="any"
                  value={edit.price}
                  onChange={(event) => setEdit({ ...edit, price: event.target.value })}
                />
              </label>
            </div>
            {formError && <p className="dube-sheet-message">{formError}</p>}
            <div className="dube-sheet-actions">
              <button
                className="dube-button dube-button-quiet"
                type="button"
                onClick={() => setSheet(null)}
              >
                {tr(lang, 'cancel')}
              </button>
              <button className="dube-button dube-button-primary" type="submit">
                {tr(lang, 'saveChanges')}
              </button>
            </div>
          </form>
        </div>
      )}

      {sheet && sheet.kind === 'send' && (
        <div className="dube-sheet-backdrop" onMouseDown={() => setSheet(null)}>
          <div
            className="dube-sheet"
            role="dialog"
            aria-modal="true"
            aria-label={tr(lang, 'sendToCustomer')}
            onMouseDown={(event) => event.stopPropagation()}
          >
            <div className="dube-sheet-handle" />
            <h2 className="dube-sheet-title">{tr(lang, 'sendToCustomer')}</h2>
            <button
              className="dube-sheet-action"
              type="button"
              onClick={() => chooseStatement('balanceSummary')}
            >
              <span className="dube-sheet-action-title">{tr(lang, 'balanceSummary')}</span>
              <span className="dube-sheet-action-sub">{tr(lang, 'balanceSummarySub')}</span>
            </button>
            <button
              className="dube-sheet-action"
              type="button"
              onClick={() => chooseStatement('fullStatement')}
            >
              <span className="dube-sheet-action-title">{tr(lang, 'fullStatement')}</span>
              <span className="dube-sheet-action-sub">{tr(lang, 'fullStatementSub')}</span>
            </button>
            <div className="dube-sheet-actions">
              <button
                className="dube-button dube-button-quiet"
                type="button"
                onClick={() => setSheet(null)}
              >
                {tr(lang, 'cancel')}
              </button>
            </div>
          </div>
        </div>
      )}

      {sheet && sheet.kind === 'review' && (
        <div className="dube-sheet-backdrop" onMouseDown={() => setSheet(null)}>
          <div
            className="dube-sheet"
            role="dialog"
            aria-modal="true"
            aria-label={tr(lang, 'reviewStatement')}
            onMouseDown={(event) => event.stopPropagation()}
          >
            <div className="dube-sheet-handle" />
            <h2 className="dube-sheet-title">{tr(lang, 'reviewStatement')}</h2>
            {sheet.isLong && (
              <p className="dube-sheet-message">{tr(lang, 'longSmsWarning')}</p>
            )}
            <p className="dube-sheet-subtitle">
              {tr(lang, 'toRecipient', { recipient: formatPhoneForDisplay(sheet.phone) })}
            </p>
            <pre className="dube-statement-preview">{sheet.text}</pre>
            <div className="dube-sheet-actions">
              <button
                className="dube-button dube-button-quiet"
                type="button"
                onClick={() => setSheet(null)}
              >
                {tr(lang, 'cancel')}
              </button>
              <button
                className="dube-button dube-button-primary"
                type="button"
                onClick={() => sendSms(sheet.phone, sheet.text)}
              >
                {tr(lang, 'sendViaSms')}
              </button>
            </div>
          </div>
        </div>
      )}

      {confirm && (
        <div className="dube-dialog-backdrop" onMouseDown={() => setConfirm(null)}>
          <div
            className="dube-dialog"
            role="alertdialog"
            aria-modal="true"
            onMouseDown={(event) => event.stopPropagation()}
          >
            <h2 className="dube-dialog-title">
              {tr(
                lang,
                confirm.kind === 'deleteCustomer' ? 'deleteCustomerTitle' : 'clearCreditTitle',
              )}
            </h2>
            <p className="dube-dialog-body">
              {confirm.kind === 'deleteCustomer'
                ? tr(lang, 'deleteCustomerBody')
                : tr(lang, 'clearCreditBody', {
                    count: confirm.unpaid.length,
                    name: customer.name,
                  })}
            </p>
            <div className="dube-dialog-actions">
              <button
                className="dube-button dube-button-quiet"
                type="button"
                onClick={() => setConfirm(null)}
              >
                {tr(lang, 'cancel')}
              </button>
              {confirm.kind === 'deleteCustomer' ? (
                <button
                  className="dube-button dube-button-danger"
                  type="button"
                  disabled={busy}
                  onClick={() => void removeCustomer()}
                >
                  {tr(lang, 'delete')}
                </button>
              ) : (
                <button
                  className="dube-button dube-button-primary"
                  type="button"
                  disabled={busy}
                  onClick={() => void clearCredit(confirm.unpaid)}
                >
                  {tr(lang, 'clearCredit')}
                </button>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
