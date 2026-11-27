import { useCallback, useEffect, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import { ethiopianDate } from '../lib/dubeFormats';
import type { AppNotification } from '../lib/dubeData';
import {
  fetchNotifications,
  markAllNotificationsRead,
  markNotificationRead,
} from '../lib/dubeData';

function amountLabel(amount: number | null | undefined): string {
  const numeric = Number(amount ?? 0);
  const safe = Number.isFinite(numeric) ? numeric : 0;
  const digits = Number.isInteger(safe) ? String(safe) : safe.toFixed(2);
  return `${digits} ETB`;
}

export function NotificationsView({
  userId,
  shopName,
  lang,
  onClose,
}: {
  userId: string;
  shopName: string;
  lang: DubeLang;
  onClose: () => void;
}) {
  const [items, setItems] = useState<AppNotification[]>([]);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async () => {
    try {
      const rows = await fetchNotifications(userId);
      setItems(
        [...rows].sort(
          (a, b) => Date.parse(b.created_at) - Date.parse(a.created_at),
        ),
      );
    } catch {
      // Keep the last successful list so the view stays usable offline.
    } finally {
      setLoading(false);
    }
  }, [userId]);

  useEffect(() => {
    void load();
  }, [load]);

  const unreadCount = items.filter((item) => !item.read).length;

  async function markRead(item: AppNotification) {
    if (item.read) return;
    setItems((current) =>
      current.map((row) =>
        row.id === item.id ? { ...row, read: true } : row,
      ),
    );
    try {
      await markNotificationRead(item.id);
    } catch {
      setItems((current) =>
        current.map((row) =>
          row.id === item.id ? { ...row, read: false } : row,
        ),
      );
    }
  }

  async function markAllRead() {
    setItems((current) => current.map((row) => ({ ...row, read: true })));
    try {
      await markAllNotificationsRead(userId);
    } catch {
      // Best effort; the next load restores the server as source of truth.
    }
  }

  return (
    <div className="dube-view dube-notifications">
      <header className="dube-notifications-header">
        <h1 className="dube-notifications-title">
          {tr(lang, 'notifications')}
        </h1>
        <div className="dube-notifications-actions">
          {unreadCount > 0 && (
            <button
              type="button"
              className="dube-mark-all-button"
              onClick={() => void markAllRead()}
            >
              {tr(lang, 'markAllRead')}
            </button>
          )}
          <button
            type="button"
            className="dube-notification-close"
            aria-label={tr(lang, 'cancel')}
            onClick={onClose}
          >
            ×
          </button>
        </div>
      </header>

      {loading ? (
        <p className="dube-notifications-loading">{tr(lang, 'loading')}</p>
      ) : items.length === 0 ? (
        <div className="dube-notifications-empty">
          <strong>{tr(lang, 'noNotifications')}</strong>
          <p>{tr(lang, 'noNotificationsSubtitle')}</p>
        </div>
      ) : (
        <ul className="dube-notification-list">
          {items.map((item) => {
            const isPayment = item.type === 'payment_received';
            return (
              <li key={item.id}>
                <button
                  type="button"
                  className={`dube-notification-row ${
                    item.read ? '' : 'dube-notification-row-unread'
                  }`}
                  onClick={() => void markRead(item)}
                >
                  <span
                    className={`dube-notification-icon ${
                      isPayment
                        ? 'dube-notification-icon-payment'
                        : 'dube-notification-icon-credit'
                    }`}
                    aria-hidden="true"
                  >
                    {isPayment ? '↙' : '↗'}
                  </span>
                  <span className="dube-notification-body">
                    <strong className="dube-notification-title">
                      {tr(
                        lang,
                        isPayment
                          ? 'paymentReceivedTitle'
                          : 'newCreditTitle',
                        { shop: item.shop_name || shopName },
                      )}
                    </strong>
                    <span className="dube-notification-amount">
                      {amountLabel(item.amount)}
                    </span>
                    <span className="dube-notification-date">
                      {ethiopianDate(item.created_at)}
                    </span>
                  </span>
                  {!item.read && (
                    <span
                      className="dube-notification-dot"
                      aria-hidden="true"
                    />
                  )}
                </button>
              </li>
            );
          })}
        </ul>
      )}
    </div>
  );
}
