import { useState, type FormEvent } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { money } from '../lib/format';
import type { Shop, CreditInput } from '../lib/dubeData';
import { recordCredit } from '../lib/dubeData';

type Form = {
  customerName: string;
  customerPhone: string;
  product: string;
  quantity: string;
  unitPrice: string;
  dueDate: string;
  notes: string;
};

type FieldErrors = Partial<
  Record<'customerName' | 'product' | 'quantity' | 'unitPrice', string>
>;

export function GiveCreditScreen({shop, lang, preselect, onClose, onSaved}: {shop: Shop; lang: DubeLang; preselect?: {name?: string; phone?: string}; onClose: () => void; onSaved: () => void}) {
  const [form, setForm] = useState<Form>(() => ({
    customerName: preselect?.name ?? '',
    customerPhone: preselect?.phone ?? '',
    product: '',
    quantity: '1',
    unitPrice: '',
    dueDate: '',
    notes: '',
  }));
  const [errors, setErrors] = useState<FieldErrors>({});
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [failure, setFailure] = useState('');

  const parsedQuantity = Number(form.quantity);
  const parsedPrice = Number(form.unitPrice);
  const total =
    (Number.isFinite(parsedQuantity) ? parsedQuantity : 0) *
    (Number.isFinite(parsedPrice) ? parsedPrice : 0);

  function setField(key: keyof Form, value: string) {
    setForm((current) => ({ ...current, [key]: value }));
    if (
      key === 'customerName' ||
      key === 'product' ||
      key === 'quantity' ||
      key === 'unitPrice'
    ) {
      setErrors((current) => ({ ...current, [key]: '' }));
    }
  }

  function validate(): FieldErrors {
    const next: FieldErrors = {};
    if (!form.customerName.trim()) next.customerName = tr(lang, 'errEnterCustomerName');
    if (!form.product.trim()) next.product = tr(lang, 'errWhatDidTheyBuy');
    const quantity = Number(form.quantity);
    if (!form.quantity.trim() || !Number.isFinite(quantity) || quantity <= 0) {
      next.quantity = tr(lang, 'errQty');
    }
    const price = Number(form.unitPrice);
    if (!form.unitPrice.trim() || !Number.isFinite(price) || price <= 0) {
      next.unitPrice = tr(lang, 'errPrice');
    }
    return next;
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (busy) return;
    setNotice('');
    setFailure('');

    const validation = validate();
    if (Object.keys(validation).length > 0) {
      setErrors(validation);
      return;
    }
    setErrors({});

    const input: CreditInput = {
      customerName: form.customerName.trim(),
      customerPhone: form.customerPhone.trim(),
      product: form.product.trim(),
      quantity: Number(form.quantity),
      unitPrice: Number(form.unitPrice),
      dueDate: form.dueDate || null,
      notes: form.notes.trim() || null,
    };

    setBusy(true);
    try {
      await recordCredit(shop.id, input);
      setNotice(tr(lang, 'creditRecordedFor', { name: input.customerName }));
      setBusy(false);
      onSaved();
    } catch (caught) {
      const detail = caught instanceof Error ? caught.message : String(caught);
      setFailure(`${tr(lang, 'couldntRecordCredit')}${detail ? ` ${detail}` : ''}`);
      setBusy(false);
    }
  }

  return (
    <section className="dube-form-screen" aria-label={tr(lang, 'giveCreditTitle')}>
      <header className="dube-form-header">
        <div className="dube-form-title-group">
          <h1>{tr(lang, 'giveCreditTitle')}</h1>
          <p className="dube-form-subtitle">{shop.shop_name}</p>
        </div>
        <button
          className="dube-icon-button"
          type="button"
          onClick={onClose}
          aria-label={tr(lang, 'cancel')}
        >
          ×
        </button>
      </header>

      <div className="dube-total-card">
        <span className="dube-total-label">{tr(lang, 'saleTotal')}</span>
        <strong className="dube-total-value">{money(total)}</strong>
        <span className="dube-total-hint">{tr(lang, 'autoCalculated')}</span>
      </div>

      <form className="dube-form" onSubmit={submit} noValidate>
        <div className="dube-form-grid">
          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'customerName')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'customerName')}
              autoComplete="name"
              value={form.customerName}
              onChange={(event) => setField('customerName', event.target.value)}
            />
            {errors.customerName && (
              <span className="dube-field-error" role="alert">{errors.customerName}</span>
            )}
          </label>

          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'customerPhone')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'customerPhone')}
              type="tel"
              inputMode="tel"
              placeholder={tr(lang, 'phoneHint')}
              value={form.customerPhone}
              onChange={(event) => setField('customerPhone', event.target.value)}
            />
          </label>

          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'product')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'product')}
              value={form.product}
              onChange={(event) => setField('product', event.target.value)}
            />
            {errors.product && (
              <span className="dube-field-error" role="alert">{errors.product}</span>
            )}
          </label>

          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'quantity')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'quantity')}
              type="number"
              min="1"
              step="1"
              value={form.quantity}
              onChange={(event) => setField('quantity', event.target.value)}
            />
            {errors.quantity && (
              <span className="dube-field-error" role="alert">{errors.quantity}</span>
            )}
          </label>

          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'unitPriceEtb')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'unitPriceEtb')}
              type="number"
              min="0"
              step="0.01"
              inputMode="decimal"
              value={form.unitPrice}
              onChange={(event) => setField('unitPrice', event.target.value)}
            />
            {errors.unitPrice && (
              <span className="dube-field-error" role="alert">{errors.unitPrice}</span>
            )}
          </label>

          <label className="dube-field">
            <span className="dube-field-label">{tr(lang, 'dueDateOptional')}</span>
            <input
              className="dube-input"
              aria-label={tr(lang, 'dueDateOptional')}
              type="date"
              value={form.dueDate}
              onChange={(event) => setField('dueDate', event.target.value)}
            />
          </label>

          <label className="dube-field dube-field--wide">
            <span className="dube-field-label">{tr(lang, 'notesOptional')}</span>
            <textarea
              className="dube-input"
              aria-label={tr(lang, 'notesOptional')}
              rows={3}
              value={form.notes}
              onChange={(event) => setField('notes', event.target.value)}
            />
          </label>
        </div>

        {failure && (
          <p className="dube-error-message" role="alert">{failure}</p>
        )}
        {notice && (
          <p className="dube-notice" role="status">{notice}</p>
        )}

        <div className="dube-form-actions">
          <button className="dube-submit" type="submit" disabled={busy}>
            {tr(lang, 'recordCreditSale')}
          </button>
        </div>

        <p className="dube-form-footer">{tr(lang, 'giveCreditFooter')}</p>
      </form>
    </section>
  );
}
