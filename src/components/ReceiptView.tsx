import { useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import {
  dateTime as formatDateTime,
  dollarMoney,
  isPendingSync,
} from '../lib/dubeFormats';
import type { Shop, Sale, Payment, Customer } from '../lib/dubeData';
import { formatPhoneForDisplay } from '../lib/phone';

type Props = {
  shop: Shop;
  customer: Customer;
  payment: Payment;
  sale?: Sale;
  lang: DubeLang;
  onClose: () => void;
};

async function copyToClipboard(text: string): Promise<boolean> {
  try {
    if (navigator.clipboard?.writeText) {
      await navigator.clipboard.writeText(text);
      return true;
    }
    const area = document.createElement('textarea');
    area.value = text;
    area.setAttribute('readonly', '');
    area.style.position = 'fixed';
    area.style.opacity = '0';
    document.body.appendChild(area);
    area.select();
    const copied = document.execCommand('copy');
    document.body.removeChild(area);
    return copied;
  } catch {
    return false;
  }
}

export function ReceiptView({ shop, customer, payment, sale, lang, onClose }: Props) {
  const [notice, setNotice] = useState('');

  const dateTime = formatDateTime(payment.created_at);
  const methodLabel = tr(lang, payment.payment_method === 'cash' ? 'cash' : 'other');
  const remaining = sale
    ? Math.max(0, Number(sale.total_price || 0) - Number(payment.amount || 0))
    : customer.balance;
  const outstanding = customer.balance;
  const phone = customer.phone ? formatPhoneForDisplay(customer.phone) : '';
  const pending = isPendingSync(payment.sync_status);
  const reference = payment.reference?.trim() || payment.id;

  /** Mirrors `DigitalReceipt.toText` from the Flutter app. */
  function receiptText(): string {
    const rows = [
      tr(lang, 'appName'),
      shop.shop_name,
      `${tr(lang, 'payment')} · ${dateTime}`,
      customer.name,
    ];
    if (phone) rows.push(`${tr(lang, 'phoneNumber')} ${phone}`);
    rows.push(`${tr(lang, 'paymentMethodLabel')} ${methodLabel}`);
    rows.push(`${tr(lang, 'totalPrice')} ${dollarMoney(Number(payment.amount || 0))}`);
    rows.push(`${tr(lang, 'remainingBalance')} ${dollarMoney(remaining)}`);
    rows.push(`${tr(lang, 'outstanding')} ${dollarMoney(outstanding)}`);
    if (reference) rows.push(`${tr(lang, 'reference')} ${reference}`);
    return `${rows.join('\n')}\n`;
  }

  async function handleCopy() {
    const copied = await copyToClipboard(receiptText());
    setNotice(tr(lang, copied ? 'receiptCopied' : 'receiptShareFailed'));
  }

  async function handleShare() {
    const text = receiptText();
    if (typeof navigator.share === 'function') {
      try {
        await navigator.share({ title: tr(lang, 'receipt'), text });
        return;
      } catch (error) {
        const name = (error as { name?: string }).name;
        if (name === 'AbortError') return;
        setNotice(tr(lang, 'receiptShareFailed'));
        return;
      }
    }
    const copied = await copyToClipboard(text);
    setNotice(tr(lang, copied ? 'receiptCopied' : 'receiptShareFailed'));
  }

  return (
    <div className="dube-receipt">
      <header className="dube-receipt-header">
        <button
          className="dube-icon-button dube-receipt-close"
          type="button"
          onClick={onClose}
          aria-label={tr(lang, 'cancel')}
          title={tr(lang, 'cancel')}
        >
          ←
        </button>
        <h1 className="dube-receipt-title">{tr(lang, 'receipt')}</h1>
        <div className="dube-receipt-actions">
          <button
            className="dube-icon-button"
            type="button"
            onClick={() => void handleCopy()}
            aria-label={tr(lang, 'copyReceipt')}
            title={tr(lang, 'copyReceipt')}
          >
            ⧉
          </button>
          <button
            className="dube-icon-button"
            type="button"
            onClick={() => void handleShare()}
            aria-label={tr(lang, 'shareReceipt')}
            title={tr(lang, 'shareReceipt')}
          >
            ↗
          </button>
        </div>
      </header>

      {notice && (
        <div className="dube-notice" role="status">
          {notice}
        </div>
      )}

      <div className="dube-receipt-body">
        {pending && (
          <div className="dube-receipt-banner">{tr(lang, 'pendingSynchronization')}</div>
        )}

        <div className="dube-receipt-card">
          <div className="dube-receipt-brand">
            <div className="dube-receipt-brand-name">{tr(lang, 'appName')}</div>
            <div className="dube-receipt-brand-caption">{tr(lang, 'receipt')}</div>
          </div>
          <div className="dube-receipt-divider" />

          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'shopName')}</span>
            <span className="dube-receipt-value">{shop.shop_name}</span>
          </div>
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'customerName')}</span>
            <span className="dube-receipt-value">{customer.name}</span>
          </div>
          {phone && (
            <div className="dube-receipt-row">
              <span className="dube-receipt-label">{tr(lang, 'phoneNumber')}</span>
              <span className="dube-receipt-value">{phone}</span>
            </div>
          )}
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'dateTime')}</span>
            <span className="dube-receipt-value">{dateTime}</span>
          </div>

          {sale && (
            <>
              <div className="dube-receipt-divider" />
              <div className="dube-receipt-line-header">
                <span>{tr(lang, 'productName')}</span>
                <span>{tr(lang, 'qtyLabel')}</span>
                <span>{tr(lang, 'unitPrice')}</span>
                <span>{tr(lang, 'totalPrice')}</span>
              </div>
              <div className="dube-receipt-line">
                <span>{sale.product_name}</span>
                <span>{sale.quantity}</span>
                <span>{dollarMoney(Number(sale.unit_price || 0))}</span>
                <span>{dollarMoney(Number(sale.total_price || 0))}</span>
              </div>
              <div className="dube-receipt-total">
                <strong>{tr(lang, 'totalPrice')}</strong>
                <strong>{dollarMoney(Number(sale.total_price || 0))}</strong>
              </div>
            </>
          )}

          <div className="dube-receipt-divider" />
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'paymentAmount')}</span>
            <span className="dube-receipt-value">{dollarMoney(Number(payment.amount || 0))}</span>
          </div>
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'paymentMethodLabel')}</span>
            <span className="dube-receipt-value">{methodLabel}</span>
          </div>
          {reference && (
            <div className="dube-receipt-row">
              <span className="dube-receipt-label">{tr(lang, 'reference')}</span>
              <span className="dube-receipt-value">{reference}</span>
            </div>
          )}
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'remainingBalance')}</span>
            <span className="dube-receipt-value dube-receipt-value-green">
              {dollarMoney(remaining)}
            </span>
          </div>

          <div className="dube-receipt-divider" />
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'transactionType')}</span>
            <span className="dube-receipt-value">{tr(lang, 'payment')}</span>
          </div>
          <div className="dube-receipt-row">
            <span className="dube-receipt-label">{tr(lang, 'outstanding')}</span>
            <span className="dube-receipt-value dube-receipt-value-accent">
              {dollarMoney(outstanding)}
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}
