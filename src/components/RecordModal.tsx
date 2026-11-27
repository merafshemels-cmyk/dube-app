import { useState, type FormEvent } from 'react';
import type { Lang } from '../lib/strings';
import { strings } from '../lib/strings';
import { normalizePhone } from '../lib/phone';
import { supabase } from '../lib/supabase';

export type RecordType = 'sale' | 'payment';

type Props = {
  type: RecordType;
  lang: Lang;
  shopId: string;
  onClose: () => void;
  onSaved: () => void;
};

type Form = {
  customerName: string;
  customerPhone: string;
  productName: string;
  quantity: string;
  unitPrice: string;
  amount: string;
  paymentMethod: 'cash' | 'other';
};

const emptyForm: Form = {
  customerName: '',
  customerPhone: '',
  productName: '',
  quantity: '1',
  unitPrice: '',
  amount: '',
  paymentMethod: 'cash',
};

export function RecordModal({ type, lang, shopId, onClose, onSaved }: Props) {
  const copy = strings[lang];
  const [form, setForm] = useState<Form>(emptyForm);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  function set<K extends keyof Form>(key: K, value: Form[K]) {
    setForm((current) => ({ ...current, [key]: value }));
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError('');

    const name = form.customerName.trim();
    if (!name) {
      setError(copy.required);
      return;
    }

    const customerPhone = normalizePhone(form.customerPhone);
    const customerName = name;
    setBusy(true);

    const { error: saveError } =
      type === 'sale'
        ? await supabase.from('transactions').insert({
            shop_id: shopId,
            customer_name: customerName,
            customer_phone: customerPhone,
            product_name: form.productName.trim(),
            quantity: Number(form.quantity) || 1,
            unit_price: Number(form.unitPrice) || 0,
            total_price: (Number(form.quantity) || 1) * (Number(form.unitPrice) || 0),
            payment_status: 'unpaid',
          })
        : await supabase.from('payments').insert({
            shop_id: shopId,
            customer_name: customerName,
            customer_phone: customerPhone,
            amount: Number(form.amount) || 0,
            payment_method: form.paymentMethod,
          });

    setBusy(false);
    if (saveError) {
      setError(saveError.message);
      return;
    }
    onSaved();
  }

  const title = type === 'sale' ? copy.recordSale : copy.recordPayment;

  return (
    <div className="modal-backdrop" role="presentation" onMouseDown={onClose}>
      <div
        className="modal-card"
        role="dialog"
        aria-modal="true"
        aria-label={title}
        onMouseDown={(event) => event.stopPropagation()}
      >
        <div className="modal-header">
          <h2>{title}</h2>
          <button className="icon-button" type="button" onClick={onClose} aria-label={copy.close}>
            ×
          </button>
        </div>

        <form className="stack" onSubmit={submit}>
          <label className="field">
            <span>{copy.customerName}</span>
            <input
              value={form.customerName}
              onChange={(event) => set('customerName', event.target.value)}
              required
            />
          </label>

          <label className="field">
            <span>{copy.customerPhone}</span>
            <input
              value={form.customerPhone}
              onChange={(event) => set('customerPhone', event.target.value)}
              inputMode="tel"
              placeholder={copy.phoneHint}
            />
          </label>

          {type === 'sale' ? (
            <>
              <label className="field">
                <span>{copy.productName}</span>
                <input
                  value={form.productName}
                  onChange={(event) => set('productName', event.target.value)}
                />
              </label>
              <div className="field-row">
                <label className="field">
                  <span>{copy.quantity}</span>
                  <input
                    type="number"
                    min="1"
                    step="1"
                    value={form.quantity}
                    onChange={(event) => set('quantity', event.target.value)}
                    required
                  />
                </label>
                <label className="field">
                  <span>{copy.unitPrice}</span>
                  <input
                    type="number"
                    min="0"
                    step="0.01"
                    value={form.unitPrice}
                    onChange={(event) => set('unitPrice', event.target.value)}
                    required
                  />
                </label>
              </div>
            </>
          ) : (
            <>
              <label className="field">
                <span>{copy.amount}</span>
                <input
                  type="number"
                  min="0.01"
                  step="0.01"
                  value={form.amount}
                  onChange={(event) => set('amount', event.target.value)}
                  required
                />
              </label>
              <label className="field">
                <span>{copy.paymentMethod}</span>
                <select
                  value={form.paymentMethod}
                  onChange={(event) =>
                    set('paymentMethod', event.target.value as Form['paymentMethod'])
                  }
                >
                  <option value="cash">{copy.cash}</option>
                  <option value="other">{copy.other}</option>
                </select>
              </label>
            </>
          )}

          {error && <p className="error-text">{error}</p>}

          <div className="modal-actions">
            <button className="ghost-button" type="button" onClick={onClose}>
              {copy.cancel}
            </button>
            <button className="primary-button" type="submit" disabled={busy}>
              {busy ? copy.saving : type === 'sale' ? copy.addSale : copy.addPayment}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
