import { useEffect, useMemo, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { money, isPendingSync } from '../lib/dubeFormats';
import type { Shop, Ledger, Customer } from '../lib/dubeData';
import { formatPhoneForDisplay } from '../lib/phone';
import { DubeAvatar } from './DubeAvatar';

export function CustomersView({
  shop,
  ledger,
  customers,
  lang,
  loading,
  error,
  onGiveCredit,
  onCustomer,
  onReload,
}: {
  shop: Shop;
  ledger: Ledger;
  customers: Customer[];
  lang: DubeLang;
  loading?: boolean;
  error?: string;
  onGiveCredit: () => void;
  onCustomer: (customer: Customer) => void;
  onReload: () => void;
}) {
  const [searchText, setSearchText] = useState('');
  const [query, setQuery] = useState('');

  useEffect(() => {
    const timer = window.setTimeout(
      () => setQuery(searchText.trim().toLowerCase()),
      250,
    );
    return () => window.clearTimeout(timer);
  }, [searchText]);

  const pendingCount = useMemo(
    () =>
      ledger.sales.filter((sale) => isPendingSync(sale.sync_status)).length +
      ledger.payments.filter((payment) => isPendingSync(payment.sync_status)).length,
    [ledger],
  );

  const visibleCustomers = useMemo(() => {
    if (!query) return customers;
    return customers.filter((customer) =>
      [customer.name, customer.phone, formatPhoneForDisplay(customer.phone)]
        .join(' ')
        .toLowerCase()
        .includes(query),
    );
  }, [customers, query]);

  return (
    <section className="dube-view" aria-label={tr(lang, 'customersTitle')}>
      <header className="dube-view-header dube-view-header--customers">
        <div className="dube-title-group">
          <h1>{tr(lang, 'customersTitle')}</h1>
          <p className="dube-view-subtitle">{shop.shop_name}</p>
        </div>
        {pendingCount > 0 && (
          <span className="dube-pending-summary">
            {tr(lang, 'pendingCountLabel', { count: pendingCount })}
          </span>
        )}
        <button className="dube-fab" type="button" onClick={onGiveCredit}>
          <span aria-hidden="true">+</span>
          {tr(lang, 'giveCredit')}
        </button>
      </header>

      <label className="dube-search">
        <span className="dube-search-icon" aria-hidden="true">⌕</span>
        <input
          className="dube-search-input"
          type="search"
          value={searchText}
          onChange={(event) => setSearchText(event.target.value)}
          placeholder={tr(lang, 'searchCustomers')}
          aria-label={tr(lang, 'searchCustomers')}
        />
      </label>

      {error ? (
        <div className="dube-state dube-state--error" role="alert">
          <h2>{tr(lang, 'couldntLoadCustomers')}</h2>
          <p className="dube-state-text">{tr(lang, 'couldntLoad')}</p>
          <button className="dube-state-action" type="button" onClick={onReload}>
            {tr(lang, 'tryAgain')}
          </button>
        </div>
      ) : loading ? (
        <div className="dube-skeleton-list" aria-hidden="true">
          {Array.from({ length: 5 }, (_unused, index) => (
            <div className="dube-skeleton-row" key={index}>
              <span className="dube-skeleton-line dube-skeleton-line--name" />
              <span className="dube-skeleton-line dube-skeleton-line--meta" />
            </div>
          ))}
        </div>
      ) : customers.length === 0 ? (
        <div className="dube-state dube-state--empty">
          <h2>{tr(lang, 'noCustomersYet')}</h2>
          <p className="dube-state-text">{tr(lang, 'noCustomersMessage')}</p>
          <button className="dube-state-action" type="button" onClick={onGiveCredit}>
            {tr(lang, 'giveCredit')}
          </button>
        </div>
      ) : visibleCustomers.length === 0 ? (
        <div className="dube-state dube-state--empty">
          <h2>{tr(lang, 'noMatches')}</h2>
          <p className="dube-state-text">
            {tr(lang, 'noMatchesQuery', { query: searchText.trim() })}
          </p>
        </div>
      ) : (
        <ul className="dube-list">
          {visibleCustomers.map((customer) => {
            const pending =
              customer.sales.some((sale) => isPendingSync(sale.sync_status)) ||
              customer.payments.some((payment) => isPendingSync(payment.sync_status));
            const owes = customer.balance > 0.01;
            return (
              <li className="dube-list-item" key={customer.key}>
                <button
                  className="dube-customer-row"
                  type="button"
                  onClick={() => onCustomer(customer)}
                >
                  <DubeAvatar name={customer.name} size={46} />
                  <span className="dube-customer-main">
                    <span className="dube-customer-name">{customer.name}</span>
                    <span className="dube-customer-meta">
                      {customer.phone
                        ? formatPhoneForDisplay(customer.phone)
                        : tr(lang, 'noPhone')}
                    </span>
                  </span>
                  <span className="dube-customer-side">
                    <span
                      className={`dube-status-chip ${
                        owes
                          ? customer.balance < 1000
                            ? 'dube-status-chip--warning'
                            : 'dube-status-chip--danger'
                          : 'dube-status-chip--success'
                      }`}
                    >
                      {owes
                        ? tr(lang, 'owesAmount', { amount: money(customer.balance) })
                        : tr(lang, 'settled')}
                    </span>
                    {pending && (
                      <span className="dube-tag dube-tag--pending">{tr(lang, 'pending')}</span>
                    )}
                  </span>
                  <span className="dube-customer-chevron" aria-hidden="true">›</span>
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </section>
  );
}
