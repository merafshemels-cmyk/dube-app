import { useEffect, useMemo, useState } from 'react';
import type { User } from '@supabase/supabase-js';
import type { DubeLang } from '../lib/dubeStrings';
import { greeting, relativeDate, tr } from '../lib/dubeAppStrings';
import { money, plainMoney, isPendingSync, phone as formatPhone } from '../lib/dubeFormats';
import type { Customer, Ledger, Shop } from '../lib/dubeData';
import { computeMetrics } from '../lib/dubeData';
import { DubeAvatar } from './DubeAvatar';
import { DubeLanguageToggle } from './DubeLanguageToggle';

type Props = {
  shop: Shop;
  ledger: Ledger;
  customers: Customer[];
  user: User;
  lang: DubeLang;
  loading?: boolean;
  error?: string;
  onLangChange: (lang: DubeLang) => void;
  onNavigate: (tab: 'customers' | 'transactions' | 'reports' | 'profile') => void;
  onGiveCredit: () => void;
  onRecordPayment: () => void;
  onCustomer: (customer: Customer) => void;
  onNotifications: () => void;
  onSignOut: () => void;
  onReload: () => void;
};

type Activity = {
  id: string;
  kind: 'sale' | 'payment';
  customer: string;
  detail: string;
  amount: number;
  date: string;
};

function fullName(user: User): string {
  const metadataName = user.user_metadata?.name;
  return String(
    metadataName || user.email || user.phone || tr('en', 'customerName'),
  );
}

export function ShopDashboard({
  shop,
  ledger,
  customers,
  user,
  lang,
  loading = false,
  error,
  onLangChange,
  onNavigate,
  onGiveCredit,
  onRecordPayment,
  onCustomer,
  onNotifications,
  onSignOut,
  onReload,
}: Props) {
  const [hidden, setHidden] = useState(false);
  const [menuOpen, setMenuOpen] = useState(false);
  const [online, setOnline] = useState(() =>
    typeof navigator === 'undefined' ? true : navigator.onLine,
  );

  useEffect(() => {
    if (typeof window === 'undefined') return;
    const handleOnline = () => setOnline(true);
    const handleOffline = () => setOnline(false);
    window.addEventListener('online', handleOnline);
    window.addEventListener('offline', handleOffline);
    return () => {
      window.removeEventListener('online', handleOnline);
      window.removeEventListener('offline', handleOffline);
    };
  }, []);

  const metrics = useMemo(() => computeMetrics(ledger, customers), [ledger, customers]);

  const owingRows = useMemo(
    () =>
      customers
        .filter((customer) => customer.balance > 0.01)
        .sort((a, b) => b.balance - a.balance)
        .slice(0, 6),
    [customers],
  );

  const activity = useMemo<Activity[]>(() => {
    const sales: Activity[] = ledger.sales.map((sale) => ({
      id: sale.id,
      kind: 'sale',
      customer: sale.customer_name || tr(lang, 'customerName'),
      detail: sale.product_name || tr(lang, 'creditSale'),
      amount: Number(sale.total_price || 0),
      date: sale.created_at,
    }));
    const payments: Activity[] = ledger.payments.map((payment) => ({
      id: payment.id,
      kind: 'payment',
      customer: payment.customer_name || tr(lang, 'customerName'),
      detail: tr(lang, 'paymentReceived'),
      amount: Number(payment.amount || 0),
      date: payment.created_at,
    }));
    return [...sales, ...payments]
      .sort((a, b) => (Date.parse(b.date) || 0) - (Date.parse(a.date) || 0))
      .slice(0, 6);
  }, [ledger, lang]);

  const pendingCount = useMemo(
    () =>
      ledger.sales.filter((row) => isPendingSync(row.sync_status)).length +
      ledger.payments.filter((row) => isPendingSync(row.sync_status)).length,
    [ledger],
  );

  const amount = (value: number) => (hidden ? '•••••' : money(value));
  const plainAmount = (value: number) => (hidden ? '•••••' : plainMoney(value));
  const name = fullName(user);
  const firstName = name.trim().split(/\s+/)[0] || '';
  const shopName = shop.shop_name.trim() || tr(lang, 'myShop');
  const showBanner = !online || pendingCount > 0;

  return (
    <div className="dube-dashboard">
      <section className="dube-hero dube-hero-gradient">
        <div className="dube-hero-top">
          <div className="dube-hero-copy">
            <h1 className="dube-greeting-line">
              {greeting(lang)}, {firstName}
            </h1>
            <p className="dube-hero-shop">{shopName}</p>
          </div>
          <div className="dube-hero-actions">
            <DubeLanguageToggle lang={lang} onChange={onLangChange} dark />
            <button
              type="button"
              className="dube-icon-button dube-bell"
              onClick={onNotifications}
              aria-label={tr(lang, 'notifications')}
              title={tr(lang, 'notifications')}
            >
              <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
                <path
                  fill="currentColor"
                  d="M12 22a2.2 2.2 0 0 0 2.2-2.2H9.8A2.2 2.2 0 0 0 12 22Zm7-6v-5.2a7 7 0 0 0-5.3-6.8V3.5a1.7 1.7 0 1 0-3.4 0v.5A7 7 0 0 0 5 10.8V16l-1.7 1.7V19h17.4v-1.3L19 16Z"
                />
              </svg>
            </button>
            <span className="dube-divider" aria-hidden="true" />
            <div className="dube-profile-menu">
              <button
                type="button"
                className="dube-profile-trigger"
                onClick={() => setMenuOpen((value) => !value)}
                aria-haspopup="menu"
                aria-expanded={menuOpen}
                title={firstName}
              >
                <DubeAvatar name={name} size={36} background="#0254EC" />
                <span className="dube-profile-name">{firstName}</span>
                <span className="dube-profile-chevron" aria-hidden="true">⌄</span>
              </button>
              {menuOpen && (
                <div className="dube-profile-dropdown" role="menu">
                  <button type="button" role="menuitem" onClick={() => { setMenuOpen(false); onNavigate('profile'); }}>
                    {tr(lang, 'profile')}
                  </button>
                  <button type="button" role="menuitem" onClick={() => { setMenuOpen(false); onSignOut(); }}>
                    {tr(lang, 'signOut')}
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>

        {loading ? (
          <div className="dube-loading" aria-busy="true">
            <div className="dube-skeleton dube-skeleton-balance" />
          </div>
        ) : error ? (
          <div className="dube-error-card" role="alert">
            <strong>{tr(lang, 'couldntLoadDashboard')}</strong>
            <span>{error}</span>
            <button type="button" onClick={onReload}>{tr(lang, 'tryAgain')}</button>
          </div>
        ) : (
          <>
            <section className="dube-balance-card">
              <div className="dube-balance-header">
                <span>{tr(lang, 'outstandingCredit')}</span>
                <button
                  type="button"
                  className="dube-visibility-button"
                  onClick={() => setHidden((value) => !value)}
                  aria-label={tr(lang, hidden ? 'showAmounts' : 'hideAmounts')}
                  title={tr(lang, hidden ? 'showAmounts' : 'hideAmounts')}
                >
                  {hidden ? (
                    <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">
                      <path fill="currentColor" d="M2 4.3 3.3 3l18 18L20 22.3l-3-3A10.7 10.7 0 0 1 12 21C6.5 21 2 15.5 2 12c0-1.5.5-3 1.3-4.3L2 4.3Zm10 2.2c4 0 7.5 3.3 8.6 5.5-.4.9-1.3 2.4-2.7 3.6L15 12.7A3.2 3.2 0 0 0 11.3 9L9.4 7.1C10.2 6.6 11.1 6.5 12 6.5ZM4.4 5.9 6.2 7.7A10.8 10.8 0 0 0 3.4 12c1 2.2 4.6 5.5 8.6 5.5 1.2 0 2.3-.3 3.3-.7l1.8 1.8c-1 .5-2.1.9-3.3.9C6.5 19.5 2 15.5 2 12c0-2 .8-4.2 2.4-6.1Z" />
                    </svg>
                  ) : (
                    <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden="true">
                      <path fill="currentColor" d="M12 5C6.5 5 2 9.5 2 12s4.5 7 10 7 10-4.5 10-7-4.5-7-10-7Zm0 12c-4 0-7.5-3.2-8.6-5C4.5 9.2 8 6.5 12 6.5s7.5 2.7 8.6 4.5C19.5 13.8 16 17 12 17Zm0-10a5 5 0 1 0 0 10 5 5 0 0 0 0-10Zm0 8a3 3 0 1 1 0-6 3 3 0 0 1 0 6Z" />
                    </svg>
                  )}
                </button>
              </div>
              <strong className="dube-balance-amount">{amount(metrics.outstanding)}</strong>
              <span className="dube-balance-subtitle">
                {tr(
                  lang,
                  metrics.customersOwing === 1 ? 'acrossCustomersOne' : 'acrossCustomersMany',
                  { count: metrics.customersOwing },
                )}
              </span>
              <div className="dube-balance-stats">
                <div className="dube-stat">
                  <strong>{plainAmount(metrics.todayCredit)}</strong>
                  <span>{tr(lang, 'todaysSales')}</span>
                </div>
                <div className="dube-stat">
                  <strong>{plainAmount(metrics.todayPayments)}</strong>
                  <span>{tr(lang, 'receivedToday')}</span>
                </div>
                <div className="dube-stat">
                  <strong>{metrics.customersOwing}</strong>
                  <span>{tr(lang, 'openDebts')}</span>
                </div>
              </div>
            </section>

            <div className="dube-quick-actions">
              <button type="button" className="dube-quick-action" onClick={onGiveCredit}>
                <span className="dube-quick-icon dube-quick-icon-green" aria-hidden="true">＋</span>
                <span className="dube-quick-label">{tr(lang, 'giveCredit')}</span>
                <span className="dube-quick-chevron" aria-hidden="true">›</span>
              </button>
              <button type="button" className="dube-quick-action" onClick={onRecordPayment}>
                <span className="dube-quick-icon dube-quick-icon-blue" aria-hidden="true">↙</span>
                <span className="dube-quick-label">{tr(lang, 'recordPayment')}</span>
                <span className="dube-quick-chevron" aria-hidden="true">›</span>
              </button>
            </div>
          </>
        )}
      </section>

      {showBanner && (
        <div className="dube-banner" role="status">
          {!online && <span>{tr(lang, 'offlineMessage')}</span>}
          {pendingCount > 0 && (
            <span>
              {tr(
                lang,
                pendingCount === 1 ? 'pendingChangeOne' : 'pendingChangeMany',
                { count: pendingCount },
              )}
            </span>
          )}
        </div>
      )}

      <section className="dube-section">
        <div className="dube-section-header">
          <h2>{tr(lang, 'customersOwing')}</h2>
          <button type="button" className="dube-link-button" onClick={() => onNavigate('customers')}>
            {tr(lang, 'viewAll')}
          </button>
        </div>
        {loading && !owingRows.length ? (
          <div className="dube-list dube-skeleton-list" aria-busy="true">
            {[0, 1, 2].map((key) => <div className="dube-skeleton dube-skeleton-row" key={key} />)}
          </div>
        ) : owingRows.length ? (
          <div className="dube-list">
            {owingRows.map((customer) => (
              <button
                type="button"
                className="dube-row"
                key={customer.key}
                onClick={() => onCustomer(customer)}
              >
                <DubeAvatar name={customer.name} size={32} />
                <span className="dube-row-main">
                  <strong>{customer.name}</strong>
                  <small>
                    {customer.phone ? formatPhone(customer.phone) : tr(lang, 'noPhone')}
                  </small>
                </span>
                <span className="dube-row-amount dube-owing">
                  {amount(customer.balance)}
                </span>
                <span className="dube-row-chevron" aria-hidden="true">›</span>
              </button>
            ))}
          </div>
        ) : (
          <div className="dube-empty-state">
            <span className="dube-empty-icon" aria-hidden="true">✓</span>
            <strong>{tr(lang, 'allSettled')}</strong>
            <p>{tr(lang, 'noOutstanding')}</p>
          </div>
        )}
      </section>

      <section className="dube-section">
        <div className="dube-section-header">
          <h2>{tr(lang, 'recentActivity')}</h2>
        </div>
        {activity.length ? (
          <div className="dube-list">
            {activity.map((item) => (
              <div className="dube-row" key={`${item.kind}-${item.id}`}>
                <span className={`dube-row-icon dube-row-${item.kind}`} aria-hidden="true">
                  {item.kind === 'sale' ? '↗' : '↙'}
                </span>
                <span className="dube-row-main">
                  <strong>{item.kind === 'payment' ? tr(lang, 'paymentReceived') : item.customer}</strong>
                  <small>
                    {item.kind === 'payment' ? item.customer : item.detail} · {relativeDate(lang, item.date)}
                  </small>
                </span>
                <strong className={`dube-row-amount dube-row-${item.kind}`}>
                  {item.kind === 'payment' ? '+' : ''}{amount(item.amount)}
                </strong>
              </div>
            ))}
          </div>
        ) : (
          <div className="dube-empty-state">
            <strong>{tr(lang, 'noActivityTitle')}</strong>
            <p>{tr(lang, 'noActivityMessage')}</p>
          </div>
        )}
      </section>
    </div>
  );
}
