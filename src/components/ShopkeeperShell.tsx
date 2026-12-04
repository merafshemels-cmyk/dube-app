import { useCallback, useEffect, useMemo, useState } from 'react';
import type { User } from '@supabase/supabase-js';
import { ONBOARDING_KEY, type DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { money } from '../lib/dubeFormats';
import type { Customer, Ledger, Payment, Sale, Shop } from '../lib/dubeData';
import { computeMetrics, createShop, fetchLedger, fetchShop, groupCustomers } from '../lib/dubeData';
import { DubeLogo } from './DubeLogo';
import { ShopDashboard } from './ShopDashboard';
import { CustomersView } from './CustomersView';
import { TransactionsView } from './TransactionsView';
import { ReportsView } from './ReportsView';
import { ProfileView } from './ProfileView';
import { NotificationsView } from './NotificationsView';
import { CustomerDetailsView } from './CustomerDetailsView';
import { GiveCreditScreen } from './GiveCreditScreen';
import { RecordPaymentScreen } from './RecordPaymentScreen';
import { ReceiptView } from './ReceiptView';

type Props = {
  user: User;
  lang: DubeLang;
  onLangChange: (lang: DubeLang) => void;
  onSignOut: () => void;
  onReplayOnboarding: () => void;
};

type Tab = 'home' | 'customers' | 'transactions' | 'reports' | 'profile';
type Preselect = { name: string; phone: string };
type Modal =
  | { kind: 'credit'; preselect?: Preselect }
  | { kind: 'payment'; preselect?: Preselect }
  | { kind: 'paymentSuccess'; payment: Payment; customer: Customer; sale?: Sale }
  | { kind: 'customer'; customer: Customer }
  | { kind: 'notifications' }
  | { kind: 'receipt'; payment: Payment; customer: Customer; sale?: Sale }
  | null;

const EMPTY_LEDGER: Ledger = { sales: [], payments: [] };

export function ShopkeeperShell({
  user,
  lang,
  onLangChange,
  onSignOut,
  onReplayOnboarding,
}: Props) {
  const [shop, setShop] = useState<Shop | null>(null);
  const [ledger, setLedger] = useState<Ledger>(EMPTY_LEDGER);
  const [customers, setCustomers] = useState<Customer[]>([]);
  const [loadingShop, setLoadingShop] = useState(true);
  const [loadingData, setLoadingData] = useState(true);
  const [shopError, setShopError] = useState('');
  const [noShop, setNoShop] = useState(false);
  const [creatingShop, setCreatingShop] = useState(false);
  const [dataError, setDataError] = useState('');
  const [tab, setTab] = useState<Tab>('home');
  const [modal, setModal] = useState<Modal>(null);
  const [sidebarPinned, setSidebarPinned] = useState(false);
  const [sidebarHover, setSidebarHover] = useState(false);

  const loadShop = useCallback(async () => {
    setLoadingShop(true);
    setShopError('');
    setNoShop(false);
    try {
      const found = await fetchShop(user.id);
      setShop(found);
    } catch (caught) {
      if (caught instanceof Error && caught.message === 'NO_SHOP') {
        setNoShop(true);
        setShop(null);
      } else {
        setShopError(caught instanceof Error ? caught.message : String(caught));
      }
    } finally {
      setLoadingShop(false);
    }
  }, [user.id]);

  const handleCreateShop = useCallback(async () => {
    setCreatingShop(true);
    setShopError('');
    try {
      const created = await createShop();
      setNoShop(false);
      setShop(created);
    } catch (caught) {
      setShopError(caught instanceof Error ? caught.message : String(caught));
    } finally {
      setCreatingShop(false);
    }
  }, []);

  const loadLedger = useCallback(async (shopId: string): Promise<Ledger | null> => {
    setLoadingData(true);
    setDataError('');
    try {
      const data = await fetchLedger(shopId);
      setLedger(data);
      setCustomers(groupCustomers(data));
      return data;
    } catch (caught) {
      setDataError(caught instanceof Error ? caught.message : String(caught));
      return null;
    } finally {
      setLoadingData(false);
    }
  }, []);

  useEffect(() => {
    void loadShop();
  }, [loadShop]);

  useEffect(() => {
    if (!shop) return;
    void loadLedger(shop.id);
  }, [shop, loadLedger]);

  const metrics = useMemo(() => computeMetrics(ledger, customers), [ledger, customers]);

  const reload = useCallback(() => {
    if (shop) {
      void loadLedger(shop.id);
    } else {
      void loadShop();
    }
  }, [shop, loadLedger, loadShop]);

  function handleReplayOnboarding() {
    try {
      localStorage.removeItem(ONBOARDING_KEY);
    } catch {
      // Storage may be unavailable in private browsing.
    }
    onReplayOnboarding();
  }

  /** Mirrors Flutter: after saving, build the receipt from the returned row. */
  async function handlePaymentSaved(saved: Payment | null) {
    if (!shop) return;
    const updated = await loadLedger(shop.id);
    if (!updated) {
      setModal(null);
      return;
    }
    const payment =
      saved ??
      [...updated.payments].sort(
        (a, b) => (Date.parse(b.created_at) || 0) - (Date.parse(a.created_at) || 0),
      )[0];
    if (!payment) {
      setModal(null);
      return;
    }
    const grouped = groupCustomers(updated);
    const customer =
      grouped.find(
        (row) => row.name === payment.customer_name && row.phone === payment.customer_phone,
      ) ?? {
        key: `payment:${payment.id}`,
        name: payment.customer_name || tr(lang, 'customerName'),
        phone: payment.customer_phone,
        sales: [],
        payments: [payment],
        totalSales: 0,
        totalPaid: Number(payment.amount || 0),
        balance: 0,
      };
    const sale = [...updated.sales]
      .filter(
        (row) =>
          row.customer_name === payment.customer_name &&
          row.customer_phone === payment.customer_phone,
      )
      .sort((a, b) => (Date.parse(b.created_at) || 0) - (Date.parse(a.created_at) || 0))[0];
    setModal({ kind: 'paymentSuccess', payment, customer, sale });
  }

  function handleCreditSaved() {
    setModal(null);
    reload();
  }

  function handleChanged() {
    reload();
  }

  const navItems: Array<{ key: Tab; label: string }> = [
    { key: 'home', label: tr(lang, 'navHome') },
    { key: 'customers', label: tr(lang, 'navCustomers') },
    { key: 'transactions', label: tr(lang, 'navTransactions') },
    { key: 'reports', label: tr(lang, 'navReports') },
    { key: 'profile', label: tr(lang, 'navProfile') },
  ];

  const sidebarCollapsed = !sidebarPinned && !sidebarHover;

  function renderNav(className: string, collapsed = false) {
    return (
      <nav className={className} aria-label={tr(lang, 'appName')}>
        {navItems.map((item) => (
          <button
            key={item.key}
            type="button"
            className={`dube-nav-item ${tab === item.key ? 'dube-nav-item-active' : ''}`}
            aria-current={tab === item.key ? 'page' : undefined}
            title={collapsed ? item.label : undefined}
            onClick={() => setTab(item.key)}
          >
            <NavIcon name={item.key} />
            <span>{item.label}</span>
          </button>
        ))}
      </nav>
    );
  }

  return (
    <div className="dube-shell">
      {shop && (
        <aside
          className={`dube-sidebar ${sidebarCollapsed ? 'dube-sidebar-collapsed' : ''}`}
          onMouseEnter={() => setSidebarHover(true)}
          onMouseLeave={() => setSidebarHover(false)}
        >
          <div className="dube-sidebar-brand">
            <DubeLogo size={34} showWordmark={!sidebarCollapsed} />
          </div>
          {renderNav('dube-sidebar-nav', sidebarCollapsed)}
          <div className="dube-sidebar-footer">
            <button
              type="button"
              className="dube-collapse-button"
              onClick={() => setSidebarPinned((value) => !value)}
              title={sidebarPinned ? 'Collapse sidebar' : 'Expand sidebar'}
              aria-label={sidebarPinned ? 'Collapse sidebar' : 'Expand sidebar'}
            >
              <span aria-hidden="true">{sidebarPinned ? '‹' : '›'}</span>
            </button>
          </div>
        </aside>
      )}

      <main className="dube-main">
        {loadingShop ? (
          <div className="dube-loading-shop" aria-busy="true">
            <div className="dube-skeleton dube-skeleton-hero" />
            <div className="dube-skeleton dube-skeleton-card" />
            <p>{tr(lang, 'loadingShop')}</p>
          </div>
        ) : noShop ? (
          <div className="dube-empty-state dube-no-shop">
            <span className="dube-no-shop-icon" aria-hidden="true">⌂</span>
            <h1>{tr(lang, 'setupShopTitle')}</h1>
            <p>{tr(lang, 'setupShopBody')}</p>
            <button
              type="button"
              onClick={() => void handleCreateShop()}
              disabled={creatingShop}
            >
              {creatingShop ? tr(lang, 'creatingShop') : tr(lang, 'createShop')}
            </button>
          </div>
        ) : shopError ? (
          <div className="dube-error-card" role="alert">
            <strong>{tr(lang, 'couldntLoadShop')}</strong>
            <span>{shopError}</span>
            <button type="button" onClick={() => void loadShop()}>
              {tr(lang, 'tryAgain')}
            </button>
          </div>
        ) : shop ? (
          <>
            {tab === 'home' && (
              <ShopDashboard
                shop={shop}
                ledger={ledger}
                customers={customers}
                user={user}
                lang={lang}
                loading={loadingData}
                error={dataError}
                onLangChange={onLangChange}
                onNavigate={setTab}
                onGiveCredit={() => setModal({ kind: 'credit' })}
                onRecordPayment={() => setModal({ kind: 'payment' })}
                onCustomer={(customer) => setModal({ kind: 'customer', customer })}
                onNotifications={() => setModal({ kind: 'notifications' })}
                onSignOut={onSignOut}
                onReload={reload}
              />
            )}

            {tab === 'customers' && (
              <CustomersView
                shop={shop}
                ledger={ledger}
                customers={customers}
                lang={lang}
                loading={loadingData}
                error={dataError}
                onGiveCredit={() => setModal({ kind: 'credit' })}
                onCustomer={(customer) => setModal({ kind: 'customer', customer })}
                onReload={reload}
              />
            )}

            {tab === 'transactions' && (
              <TransactionsView
                shop={shop}
                ledger={ledger}
                customers={customers}
                lang={lang}
                loading={loadingData}
                error={dataError}
                onGiveCredit={() => setModal({ kind: 'credit' })}
                onRecordPayment={() => setModal({ kind: 'payment' })}
                onReload={reload}
              />
            )}

            {tab === 'reports' && (
              <ReportsView ledger={ledger} customers={customers} lang={lang} />
            )}

            {tab === 'profile' && (
              <ProfileView
                user={user}
                shop={shop}
                lang={lang}
                pendingCount={metrics.pendingCount}
                onSignOut={onSignOut}
                onReplayOnboarding={handleReplayOnboarding}
                onNotifications={() => setModal({ kind: 'notifications' })}
              />
            )}
          </>
        ) : null}
      </main>

      {shop && renderNav('dube-bottom-nav')}

      {shop && modal && (
        <div className="dube-modal-layer">
          {modal.kind === 'credit' && (
            <GiveCreditScreen
              shop={shop}
              lang={lang}
              preselect={modal.preselect}
              onClose={() => setModal(null)}
              onSaved={handleCreditSaved}
            />
          )}
          {modal.kind === 'payment' && (
            <RecordPaymentScreen
              shop={shop}
              ledger={ledger}
              customers={customers}
              lang={lang}
              preselect={modal.preselect}
              onClose={() => setModal(null)}
              onSaved={(saved) => void handlePaymentSaved(saved)}
            />
          )}
          {modal.kind === 'paymentSuccess' && (
            <div className="dube-success-screen" role="dialog" aria-modal="true">
              <span className="dube-success-icon" aria-hidden="true">✓</span>
              <h2>{tr(lang, 'paymentRecorded')}</h2>
              <p>
                {tr(lang, 'paymentFrom', {
                  amount: money(Number(modal.payment.amount || 0)),
                  customer: modal.customer.name,
                })}
              </p>
              <button
                type="button"
                className="dube-primary-button"
                onClick={() =>
                  setModal({
                    kind: 'receipt',
                    payment: modal.payment,
                    customer: modal.customer,
                    sale: modal.sale,
                  })
                }
              >
                {tr(lang, 'viewReceipt')}
              </button>
              <button type="button" className="dube-secondary-button" onClick={() => setModal(null)}>
                {tr(lang, 'done')}
              </button>
            </div>
          )}
          {modal.kind === 'customer' && (
            <CustomerDetailsView
              shop={shop}
              customer={modal.customer}
              lang={lang}
              onClose={() => setModal(null)}
              onGiveCredit={(preselect) => setModal({ kind: 'credit', preselect })}
              onRecordPayment={(preselect) => setModal({ kind: 'payment', preselect })}
              onChanged={handleChanged}
            />
          )}
          {modal.kind === 'notifications' && (
            <NotificationsView
              userId={user.id}
              shopName={shop.shop_name}
              lang={lang}
              onClose={() => setModal(null)}
            />
          )}
          {modal.kind === 'receipt' && (
            <ReceiptView
              shop={shop}
              customer={modal.customer}
              payment={modal.payment}
              sale={modal.sale}
              lang={lang}
              onClose={() => setModal(null)}
            />
          )}
        </div>
      )}
    </div>
  );
}

function NavIcon({ name }: { name: Tab }) {
  const paths: Record<Tab, string> = {
    home: 'M3 11.5 12 4l9 7.5V21h-6v-6H9v6H3v-9.5Z',
    customers:
      'M8 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8Zm8 0a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM2 20a6 6 0 0 1 12 0H2Zm14-1h6a4 4 0 0 0-6-3.4',
    transactions:
      'M4 8h13l-3-3 1.4-1.4L21 9l-5.6 5.4L14 13l3-3H4V8Zm16 8H7l3 3-1.4 1.4L3 16l5.6-5.4L10 12l-3 3h13v1Z',
    reports: 'M4 20h16v2H2V2h2v18Zm3-6h3v5H7v-5Zm5-5h3v10h-3V9Zm5-6h3v16h-3V3Z',
    profile:
      'M12 12a5 5 0 1 0 0-10 5 5 0 0 0 0 10Zm0 2c-5 0-9 3-9 6v2h18v-2c0-3-4-6-9-6Z',
  };
  return (
    <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
      <path fill="currentColor" d={paths[name]} />
    </svg>
  );
}
