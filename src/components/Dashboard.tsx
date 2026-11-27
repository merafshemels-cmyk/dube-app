import { useCallback, useEffect, useMemo, useState } from 'react';
import type { User } from '@supabase/supabase-js';
import type { Lang } from '../lib/strings';
import { strings } from '../lib/strings';
import { dateLabel, money } from '../lib/format';
import { formatPhoneForDisplay } from '../lib/phone';
import { supabase } from '../lib/supabase';
import { LanguageToggle } from './LanguageToggle';
import { RecordModal, type RecordType } from './RecordModal';

type Shop = { id: string; shop_name: string };
type Sale = {
  id: string;
  shop_id: string;
  customer_name: string;
  customer_phone: string;
  product_name: string;
  quantity: number;
  unit_price: number;
  total_price: number;
  payment_status: string;
  created_at: string;
};
type Payment = {
  id: string;
  shop_id: string;
  customer_name: string;
  customer_phone: string;
  amount: number;
  payment_method: string;
  created_at: string;
};
type Tab = 'overview' | 'customers' | 'transactions' | 'payments';
type CustomerRow = {
  key: string;
  name: string;
  phone: string;
  sales: number;
  payments: number;
  balance: number;
};

type Props = {
  user: User;
  lang: Lang;
  onLangChange: (lang: Lang) => void;
  onSignOut: () => void;
};

export function Dashboard({ user, lang, onLangChange, onSignOut }: Props) {
  const copy = strings[lang];
  const [shops, setShops] = useState<Shop[]>([]);
  const [sales, setSales] = useState<Sale[]>([]);
  const [payments, setPayments] = useState<Payment[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const [tab, setTab] = useState<Tab>('overview');
  const [modal, setModal] = useState<RecordType | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const { data: shopData, error: shopError } = await supabase
        .from('shops')
        .select('id, shop_name')
        .eq('owner_id', user.id);
      if (shopError) throw shopError;

      const foundShops = (shopData ?? []) as Shop[];
      setShops(foundShops);
      if (!foundShops.length) {
        setSales([]);
        setPayments([]);
        return;
      }

      const ids = foundShops.map((shop) => shop.id);
      const [saleResult, paymentResult] = await Promise.all([
        supabase
          .from('transactions')
          .select('*')
          .in('shop_id', ids)
          .order('created_at', { ascending: false }),
        supabase
          .from('payments')
          .select('*')
          .in('shop_id', ids)
          .order('created_at', { ascending: false }),
      ]);
      if (saleResult.error) throw saleResult.error;
      if (paymentResult.error) throw paymentResult.error;
      setSales((saleResult.data ?? []) as Sale[]);
      setPayments((paymentResult.data ?? []) as Payment[]);
    } catch (caught) {
      setError(caught instanceof Error ? caught.message : String(caught));
    } finally {
      setLoading(false);
    }
  }, [user.id]);

  useEffect(() => {
    void load();
  }, [load]);

  const metrics = useMemo(() => {
    const creditTotal = sales.reduce((sum, sale) => sum + Number(sale.total_price || 0), 0);
    const paymentTotal = payments.reduce((sum, payment) => sum + Number(payment.amount || 0), 0);
    const startOfToday = new Date();
    startOfToday.setHours(0, 0, 0, 0);
    const todayPayments = payments
      .filter((payment) => new Date(payment.created_at) >= startOfToday)
      .reduce((sum, payment) => sum + Number(payment.amount || 0), 0);
    return {
      creditTotal,
      paymentTotal,
      outstanding: Math.max(0, creditTotal - paymentTotal),
      todayPayments,
    };
  }, [sales, payments]);

  const customerRows = useMemo(() => {
    const rows = new Map<string, CustomerRow>();
    const ensure = (name: string, phone: string) => {
      const key = phone || name || copy.customer;
      if (!rows.has(key)) {
        rows.set(key, { key, name: name || copy.customer, phone, sales: 0, payments: 0, balance: 0 });
      }
      return rows.get(key)!;
    };
    for (const sale of sales) {
      const row = ensure(sale.customer_name, sale.customer_phone);
      row.sales += Number(sale.total_price || 0);
    }
    for (const payment of payments) {
      const row = ensure(payment.customer_name, payment.customer_phone);
      row.payments += Number(payment.amount || 0);
    }
    return [...rows.values()]
      .map((row) => ({ ...row, balance: Math.max(0, row.sales - row.payments) }))
      .sort((a, b) => b.balance - a.balance);
  }, [sales, payments, copy.customer]);

  const activity = useMemo(
    () =>
      [
        ...sales.map((sale) => ({
          id: sale.id,
          kind: 'sale' as const,
          name: sale.customer_name || copy.customer,
          detail: sale.product_name || copy.sales,
          amount: Number(sale.total_price || 0),
          date: sale.created_at,
        })),
        ...payments.map((payment) => ({
          id: payment.id,
          kind: 'payment' as const,
          name: payment.customer_name || copy.customer,
          detail: copy.payments,
          amount: Number(payment.amount || 0),
          date: payment.created_at,
        })),
      ]
        .sort((a, b) => Date.parse(b.date) - Date.parse(a.date))
        .slice(0, 8),
    [sales, payments, copy.customer, copy.payments, copy.sales],
  );

  const displayName = user.phone
    ? formatPhoneForDisplay(user.phone)
    : user.email || copy.customer;

  async function signOut() {
    await supabase.auth.signOut();
    onSignOut();
  }

  async function handleSaved() {
    setModal(null);
    setNotice(copy.saleSaved);
    await load();
  }

  return (
    <div className="app-shell">
      <header className="app-header">
        <div className="header-brand">
          <div className="brand-mark small">D</div>
          <div>
            <strong>{copy.appName}</strong>
            <span>{copy.tagline}</span>
          </div>
        </div>
        <div className="header-actions">
          <LanguageToggle lang={lang} onChange={onLangChange} label={copy.language} />
          <button className="ghost-button light" type="button" onClick={() => void load()}>
            {copy.refresh}
          </button>
          <button className="ghost-button light" type="button" onClick={() => void signOut()}>
            {copy.signOut}
          </button>
        </div>
      </header>

      <main className="dashboard">
        <div className="page-title">
          <div>
            <p className="eyebrow">{copy.signedInAs} · {displayName}</p>
            <h1>{copy.welcome}</h1>
          </div>
          <div className="action-row">
            <button className="secondary-button" type="button" onClick={() => setModal('payment')}>
              {copy.recordPayment}
            </button>
            <button className="primary-button" type="button" onClick={() => setModal('sale')}>
              {copy.recordSale}
            </button>
          </div>
        </div>

        {error && <div className="error-banner">{error}</div>}
        {notice && <div className="success-banner">{notice}</div>}

        {loading ? (
          <div className="loading-card">{copy.signingIn}</div>
        ) : shops.length === 0 ? (
          <div className="empty-card">
            <h2>{copy.noShopTitle}</h2>
            <p>{copy.noShopBody}</p>
          </div>
        ) : (
          <>
            <nav className="tabs" aria-label={copy.records}>
              {(['overview', 'customers', 'transactions', 'payments'] as Tab[]).map((item) => (
                <button
                  key={item}
                  type="button"
                  className={tab === item ? 'active' : ''}
                  onClick={() => setTab(item)}
                >
                  {copy[item]}
                </button>
              ))}
            </nav>

            {tab === 'overview' && (
              <>
                <section className="stat-grid">
                  <StatCard label={copy.outstanding} value={money(metrics.outstanding)} accent="navy" />
                  <StatCard label={copy.creditSales} value={money(metrics.creditTotal)} accent="blue" />
                  <StatCard label={copy.paymentsToday} value={money(metrics.todayPayments)} accent="green" />
                  <StatCard label={copy.owingCustomers} value={String(customerRows.filter((row) => row.balance > 0).length)} accent="orange" />
                </section>

                <section className="panel">
                  <div className="panel-header">
                    <h2>{copy.recentActivity}</h2>
                    <span>{shops[0]?.shop_name}</span>
                  </div>
                  {activity.length ? (
                    <ul className="activity-list">
                      {activity.map((item) => (
                        <li key={`${item.kind}-${item.id}`}>
                          <div className={`activity-icon ${item.kind}`}>
                            {item.kind === 'sale' ? '↗' : '↙'}
                          </div>
                          <div className="activity-copy">
                            <strong>{item.name}</strong>
                            <span>{item.detail} · {dateLabel(item.date)}</span>
                          </div>
                          <strong className={item.kind === 'sale' ? 'amount-sale' : 'amount-payment'}>
                            {item.kind === 'sale' ? '+' : '−'}{money(item.amount)}
                          </strong>
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="empty-text">{copy.noRecords}</p>
                  )}
                </section>
              </>
            )}

            {tab === 'customers' && (
              <section className="panel">
                <div className="panel-header">
                  <h2>{copy.customers}</h2>
                  <span>{customerRows.length}</span>
                </div>
                {customerRows.length ? (
                  <div className="table-wrap">
                    <table>
                      <thead>
                        <tr>
                          <th>{copy.customerName}</th>
                          <th>{copy.customerPhone}</th>
                          <th>{copy.sales}</th>
                          <th>{copy.payments}</th>
                          <th>{copy.outstanding}</th>
                        </tr>
                      </thead>
                      <tbody>
                        {customerRows.map((row) => (
                          <tr key={row.key}>
                            <td><strong>{row.name}</strong></td>
                            <td>{row.phone ? formatPhoneForDisplay(row.phone) : '—'}</td>
                            <td>{money(row.sales)}</td>
                            <td>{money(row.payments)}</td>
                            <td><strong className={row.balance > 0 ? 'amount-sale' : ''}>{money(row.balance)}</strong></td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                ) : (
                  <p className="empty-text">{copy.emptyCustomers}</p>
                )}
              </section>
            )}

            {tab === 'transactions' && (
              <section className="panel">
                <div className="panel-header">
                  <h2>{copy.transactions}</h2>
                  <span>{sales.length}</span>
                </div>
                {sales.length ? (
                  <div className="table-wrap">
                    <table>
                      <thead>
                        <tr>
                          <th>{copy.date}</th>
                          <th>{copy.customer}</th>
                          <th>{copy.productName}</th>
                          <th>{copy.quantity}</th>
                          <th>{copy.total}</th>
                          <th>{copy.status}</th>
                        </tr>
                      </thead>
                      <tbody>
                        {sales.map((sale) => (
                          <tr key={sale.id}>
                            <td>{dateLabel(sale.created_at)}</td>
                            <td><strong>{sale.customer_name || copy.customer}</strong></td>
                            <td>{sale.product_name || '—'}</td>
                            <td>{Number(sale.quantity || 0)}</td>
                            <td>{money(Number(sale.total_price || 0))}</td>
                            <td>
                              <span className={`chip ${sale.payment_status === 'paid' ? 'paid' : 'unpaid'}`}>
                                {sale.payment_status === 'paid' ? copy.paid : copy.unpaid}
                              </span>
                            </td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                ) : (
                  <p className="empty-text">{copy.emptyTransactions}</p>
                )}
              </section>
            )}

            {tab === 'payments' && (
              <section className="panel">
                <div className="panel-header">
                  <h2>{copy.payments}</h2>
                  <span>{payments.length}</span>
                </div>
                {payments.length ? (
                  <div className="table-wrap">
                    <table>
                      <thead>
                        <tr>
                          <th>{copy.date}</th>
                          <th>{copy.customer}</th>
                          <th>{copy.paymentMethod}</th>
                          <th>{copy.amount}</th>
                        </tr>
                      </thead>
                      <tbody>
                        {payments.map((payment) => (
                          <tr key={payment.id}>
                            <td>{dateLabel(payment.created_at)}</td>
                            <td><strong>{payment.customer_name || copy.customer}</strong></td>
                            <td>{payment.payment_method === 'cash' ? copy.cash : copy.other}</td>
                            <td><strong className="amount-payment">{money(Number(payment.amount || 0))}</strong></td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                ) : (
                  <p className="empty-text">{copy.noRecords}</p>
                )}
              </section>
            )}
          </>
        )}
      </main>

      {modal && (
        <RecordModal
          type={modal}
          lang={lang}
          shopId={shops[0].id}
          onClose={() => setModal(null)}
          onSaved={() => void handleSaved()}
        />
      )}
    </div>
  );
}

function StatCard({
  label,
  value,
  accent,
}: {
  label: string;
  value: string;
  accent: 'navy' | 'blue' | 'green' | 'orange';
}) {
  return (
    <div className={`stat-card ${accent}`}>
      <span>{label}</span>
      <strong>{value}</strong>
    </div>
  );
}
