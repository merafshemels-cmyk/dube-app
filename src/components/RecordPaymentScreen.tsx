import { useMemo, useState, type FormEvent } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { money } from '../lib/format';
import type { Shop, Ledger, Customer, Payment, PaymentInput } from '../lib/dubeData';
import { recordPayment } from '../lib/dubeData';
import { formatPhoneForDisplay } from '../lib/phone';
import { DubeAvatar } from './DubeAvatar';

type Method = 'cash' | 'other';
type FormErrors = { name?: string; amount?: string; submit?: string };

function findCustomer(customers: Customer[], name?: string, phone?: string): Customer | null {
  const typedName = (name ?? '').trim().toLowerCase();
  const typedPhone = (phone ?? '').trim();
  if (!typedName && !typedPhone) return null;
  if (typedPhone) {
    const byPhone = customers.find((customer) => customer.phone.trim() === typedPhone);
    if (byPhone) return byPhone;
  }
  return customers.find((customer) => customer.name.trim().toLowerCase() === typedName) ?? null;
}

export function RecordPaymentScreen({shop, ledger, customers, lang, preselect, onClose, onSaved}: {shop: Shop; ledger: Ledger; customers: Customer[]; lang: DubeLang; preselect?: {name?: string; phone?: string}; onClose: () => void; onSaved: (payment: Payment | null) => void}) {
  const [name, setName] = useState(preselect?.name ?? '');
  const [phone, setPhone] = useState(preselect?.phone ?? '');
  const [amount, setAmount] = useState('');
  const [notes, setNotes] = useState('');
  const [method, setMethod] = useState<Method>('cash');
  const [selected, setSelected] = useState<Customer | null>(() =>
    findCustomer(customers, preselect?.name, preselect?.phone),
  );
  const [pickerOpen, setPickerOpen] = useState(false);
  const [pickerQuery, setPickerQuery] = useState('');
  const [errors, setErrors] = useState<FormErrors>({});
  const [busy, setBusy] = useState(false);

  const amountValue = Number(amount.replace(/,/g, ''));

  // The Flutter screen shows the balance from before this payment is recorded.
  // Prefer the selected customer's grouped balance, but derive it from the
  // ledger when the shopkeeper typed a name by hand.
  const openBalance = useMemo(() => {
    if (selected) return Math.max(0, selected.balance);
    const typedName = name.trim().toLowerCase();
    const typedPhone = phone.trim();
    if (!typedName && !typedPhone) return 0;
    const matches = (rowName: string, rowPhone: string) => {
      if (typedPhone && rowPhone.trim() === typedPhone) return true;
      return !typedPhone && typedName && rowName.trim().toLowerCase() === typedName;
    };
    const credit = ledger.sales
      .filter((sale) => matches(sale.customer_name, sale.customer_phone))
      .reduce((sum, sale) => sum + Number(sale.total_price || 0), 0);
    const paid = ledger.payments
      .filter((payment) => matches(payment.customer_name, payment.customer_phone))
      .reduce((sum, payment) => sum + Number(payment.amount || 0), 0);
    return Math.max(0, credit - paid);
  }, [selected, name, phone, ledger]);

  const pickerResults = useMemo(() => {
    const q = pickerQuery.trim().toLowerCase();
    if (!q) return customers;
    return customers.filter(
      (customer) =>
        customer.name.toLowerCase().includes(q) ||
        customer.phone.toLowerCase().includes(q) ||
        formatPhoneForDisplay(customer.phone).toLowerCase().includes(q),
    );
  }, [customers, pickerQuery]);

  function changeName(value: string) {
    setName(value);
    setErrors((current) => ({ ...current, name: undefined, submit: undefined }));
    const typed = value.trim().toLowerCase();
    const exact = customers.filter((customer) => customer.name.trim().toLowerCase() === typed);
    const matches = exact.length
      ? exact
      : typed
        ? customers.filter((customer) => customer.name.trim().toLowerCase().includes(typed))
        : [];
    // Only link a customer when the typed name identifies exactly one person.
    if (matches.length === 1) {
      const match = matches[0];
      setSelected(match);
      if (!preselect?.phone) setPhone(match.phone);
    } else {
      setSelected((current) =>
        current && current.name.trim().toLowerCase() === typed ? current : null,
      );
    }
  }

  function pickCustomer(customer: Customer) {
    setSelected(customer);
    setName(customer.name);
    setPhone(customer.phone);
    setErrors({});
    setPickerOpen(false);
    setPickerQuery('');
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const customerName = name.trim();
    const nextErrors: FormErrors = {};
    if (!customerName) nextErrors.name = tr(lang, 'errEnterCustomerName');
    if (!Number.isFinite(amountValue) || amountValue <= 0) {
      nextErrors.amount = tr(lang, 'errEnterAmount');
    }
    if (nextErrors.name || nextErrors.amount) {
      setErrors(nextErrors);
      return;
    }

    const input: PaymentInput = {
      customerName,
      customerPhone: phone.trim(),
      amount: amountValue,
      paymentMethod: method,
      notes: notes.trim() || null,
    };
    setErrors({});
    setBusy(true);
    try {
      const saved = await recordPayment(shop.id, input);
      setBusy(false);
      onSaved(saved);
    } catch {
      setBusy(false);
      setErrors({ submit: tr(lang, 'couldntRecordPayment') });
    }
  }

  return (
    <div className="dube-form-screen">
      <header className="dube-form-header">
        <button
          type="button"
          className="dube-icon-button"
          aria-label={tr(lang, 'cancel')}
          onClick={onClose}
        >
          ←
        </button>
        <h1 className="dube-form-title">{tr(lang, 'recordPaymentTitle')}</h1>
        <span className="dube-form-shop">{shop.shop_name}</span>
      </header>

      <form className="dube-form-body" onSubmit={(event) => void submit(event)} noValidate>
        <section className="dube-card">
          <p className="dube-card-label">{tr(lang, 'collectingFrom')}</p>
          <div className="dube-collecting-row">
            <DubeAvatar name={name.trim() || '?'} size={44} />
            <div className="dube-collecting-copy">
              <strong className="dube-collecting-name">
                {name.trim() || tr(lang, 'noCustomerSelected')}
              </strong>
              <span className="dube-collecting-phone">
                {phone.trim() ? formatPhoneForDisplay(phone.trim()) : tr(lang, 'noPhone')}
              </span>
            </div>
            <button
              type="button"
              className="dube-secondary"
              aria-label={tr(lang, 'chooseCustomer')}
              onClick={() => setPickerOpen(true)}
            >
              {tr(lang, 'choose')}
            </button>
          </div>
          {openBalance > 0 && (
            <div className="dube-balance-row">
              <span>{tr(lang, 'openBalance')}</span>
              <strong>{money(openBalance)}</strong>
            </div>
          )}
        </section>

        <label className="dube-field" htmlFor="dube-payment-name">
          <span>{tr(lang, 'customerName')}</span>
          <input
            id="dube-payment-name"
            className="dube-input"
            value={name}
            onChange={(event) => changeName(event.target.value)}
            autoComplete="off"
            aria-invalid={Boolean(errors.name)}
          />
        </label>
        {errors.name && <p className="dube-form-error" role="alert">{errors.name}</p>}

        <label className="dube-field" htmlFor="dube-payment-amount">
          <span>{tr(lang, 'amountEtb')}</span>
          <span className="dube-amount-wrap">
            <input
              id="dube-payment-amount"
              className="dube-input"
              type="number"
              min="0"
              step="0.01"
              inputMode="decimal"
              value={amount}
              onChange={(event) => {
                setAmount(event.target.value);
                setErrors((current) => ({ ...current, amount: undefined, submit: undefined }));
              }}
              aria-invalid={Boolean(errors.amount)}
            />
            {Number.isFinite(amountValue) && amountValue > 0 && (
              <span className="dube-chip dube-chip-paid">
                {tr(lang, method === 'cash' ? 'cash' : 'other')}
              </span>
            )}
          </span>
        </label>
        {errors.amount && <p className="dube-form-error" role="alert">{errors.amount}</p>}

        <div className="dube-segmented" role="group" aria-label={tr(lang, 'paymentMethodLabel')}>
          {(['cash', 'other'] as Method[]).map((option) => (
            <button
              key={option}
              type="button"
              className={`dube-segment ${method === option ? 'dube-segment-selected' : ''}`}
              aria-pressed={method === option}
              onClick={() => setMethod(option)}
            >
              {tr(lang, option)}
            </button>
          ))}
        </div>

        <label className="dube-field" htmlFor="dube-payment-notes">
          <span>{tr(lang, 'notesOptional')}</span>
          <textarea
            id="dube-payment-notes"
            className="dube-textarea"
            rows={2}
            value={notes}
            onChange={(event) => setNotes(event.target.value)}
          />
        </label>

        {errors.submit && <p className="dube-form-error" role="alert">{errors.submit}</p>}

        <button type="submit" className="dube-primary" disabled={busy}>
          {tr(lang, 'recordPaymentTitle')}
        </button>
        <p className="dube-form-footer">{tr(lang, 'paymentFooter')}</p>
      </form>

      {pickerOpen && (
        <div
          className="dube-picker-backdrop"
          role="presentation"
          onClick={() => setPickerOpen(false)}
        >
          <div
            className="dube-picker-sheet"
            role="dialog"
            aria-modal="true"
            aria-label={tr(lang, 'chooseCustomer')}
            onClick={(event) => event.stopPropagation()}
          >
            <div className="dube-picker-header">
              <h2>{tr(lang, 'chooseCustomer')}</h2>
              <button
                type="button"
                className="dube-icon-button"
                aria-label={tr(lang, 'cancel')}
                onClick={() => setPickerOpen(false)}
              >
                ×
              </button>
            </div>
            <input
              className="dube-picker-search"
              type="search"
              value={pickerQuery}
              onChange={(event) => setPickerQuery(event.target.value)}
              placeholder={tr(lang, 'searchCustomers')}
              aria-label={tr(lang, 'searchCustomers')}
            />
            {customers.length === 0 ? (
              <div className="dube-picker-empty">
                <strong>{tr(lang, 'noCustomersYet')}</strong>
                <p>{tr(lang, 'recordFirstCredit')}</p>
              </div>
            ) : pickerResults.length === 0 ? (
              <div className="dube-picker-empty">
                <strong>{tr(lang, 'noMatches')}</strong>
                <p>{tr(lang, 'noMatchesQuery', { query: pickerQuery.trim() })}</p>
              </div>
            ) : (
              <ul className="dube-picker-list">
                {pickerResults.map((customer) => (
                  <li key={customer.key}>
                    <button
                      type="button"
                      className="dube-picker-row"
                      onClick={() => pickCustomer(customer)}
                    >
                      <DubeAvatar name={customer.name} size={40} />
                      <span className="dube-picker-copy">
                        <strong className="dube-picker-name">{customer.name}</strong>
                        <span className="dube-picker-phone">
                          {customer.phone.trim()
                            ? formatPhoneForDisplay(customer.phone.trim())
                            : tr(lang, 'noPhone')}
                        </span>
                      </span>
                      <span className="dube-picker-balance">{money(customer.balance)}</span>
                    </button>
                  </li>
                ))}
              </ul>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
