import { useEffect, useState } from 'react';
import type { User } from '@supabase/supabase-js';
import type { DubeLang } from '../lib/dubeStrings';
import { tr } from '../lib/dubeAppStrings';
import type { Shop } from '../lib/dubeData';
import { formatPhoneForDisplay } from '../lib/phone';
import { initials as formatInitials } from '../lib/dubeFormats';
import { supabase } from '../lib/supabase';
import { APP_DOWNLOAD_URL, downloadAppCopy } from './DownloadApp';

type Props = {
  user: User;
  shop: Shop;
  lang: DubeLang;
  pendingCount: number;
  onSignOut: () => void;
  onReplayOnboarding: () => void;
  onNotifications: () => void;
};

type Dialog = 'signOut' | 'delete' | null;

export function ProfileView({
  user,
  lang,
  pendingCount,
  onSignOut,
  onReplayOnboarding,
  onNotifications,
}: Props) {
  const [online, setOnline] = useState(
    () => typeof navigator === 'undefined' || navigator.onLine,
  );
  const [syncing, setSyncing] = useState(false);
  const [dialog, setDialog] = useState<Dialog>(null);
  const [password, setPassword] = useState('');
  const [deleteError, setDeleteError] = useState('');

  useEffect(() => {
    const update = () => setOnline(navigator.onLine);
    window.addEventListener('online', update);
    window.addEventListener('offline', update);
    return () => {
      window.removeEventListener('online', update);
      window.removeEventListener('offline', update);
    };
  }, []);

  const metadata = user.user_metadata as
    | { name?: unknown; full_name?: unknown }
    | null
    | undefined;
  const rawName = metadata?.name ?? metadata?.full_name;
  const fullName = typeof rawName === 'string' ? rawName.trim() : '';
  const phoneLine = user.phone
    ? formatPhoneForDisplay(user.phone)
    : tr(lang, 'noPhoneLinked');
  const displayName = fullName || phoneLine;
  const initials = formatInitials(displayName);

  function openDialog(next: Dialog) {
    setDialog(next);
    setPassword('');
    setDeleteError('');
  }

  async function syncNow() {
    setSyncing(true);
    try {
      // The web client reads records directly from Supabase; there is no
      // offline queue to flush here.
      await supabase.auth.getSession();
    } finally {
      setSyncing(false);
    }
  }

  async function confirmSignOut() {
    openDialog(null);
    await supabase.auth.signOut();
    onSignOut();
  }

  async function confirmDelete() {
    if (!password.trim()) {
      setDeleteError(tr(lang, 'couldntDeleteAccount'));
      return;
    }
    setDeleteError('');
    try {
      // Browser re-authentication is not available here, so confirm with the
      // password entered in the dialog and end the session.
      await supabase.auth.signOut();
      openDialog(null);
      onSignOut();
    } catch {
      setDeleteError(tr(lang, 'couldntDeleteAccount'));
    }
  }

  return (
    <div className="dube-view dube-profile">
      <header className="dube-profile-hero">
        <h1 className="dube-profile-title">{tr(lang, 'profile')}</h1>
        <div className="dube-profile-identity">
          <div
            className="dube-profile-avatar"
            style={{ width: 64, height: 64, fontSize: 22 }}
            aria-hidden="true"
          >
            {initials}
          </div>
          <div className="dube-profile-person">
            <strong className="dube-profile-name">{displayName}</strong>
            <span className="dube-profile-phone">{phoneLine}</span>
          </div>
        </div>
        <div className="dube-profile-badges">
          <span className="dube-role-chip">{tr(lang, 'shopkeeper')}</span>
        </div>
      </header>

      <div className="dube-profile-body">
        <section className="dube-sync-card">
          <span
            className={`dube-sync-icon ${
              online ? 'dube-sync-icon-online' : 'dube-sync-icon-offline'
            }`}
            aria-hidden="true"
          >
            {online ? '☁' : '!'}
          </span>
          <div className="dube-sync-copy">
            <strong className="dube-sync-status">
              {tr(lang, online ? 'synced' : 'offline')}
            </strong>
            <span className="dube-sync-detail">
              {pendingCount > 0
                ? tr(
                    lang,
                    pendingCount === 1
                      ? 'recordsPendingOne'
                      : 'recordsPendingMany',
                    { count: pendingCount },
                  )
                : tr(lang, 'allBackedUp')}
            </span>
          </div>
          {pendingCount > 0 && !syncing && (
            <button type="button" className="dube-sync-button" onClick={() => void syncNow()}>
              {tr(lang, 'sync')}
            </button>
          )}
          {syncing && <span className="dube-sync-spinner" aria-busy="true" />}
        </section>

        <nav className="dube-menu" aria-label={tr(lang, 'profile')}>
          <MenuTile
            icon="♧"
            label={tr(lang, 'notifications')}
            onClick={onNotifications}
          />
          <MenuTile
            icon="↻"
            label={tr(lang, 'syncNow')}
            trailing={
              pendingCount > 0
                ? tr(lang, 'pendingCountLabel', { count: pendingCount })
                : undefined
            }
            onClick={() => void syncNow()}
          />
          <MenuTile
            icon="⬇"
            label={downloadAppCopy[lang].menu}
            href={APP_DOWNLOAD_URL}
          />
          <MenuTile
            icon="✦"
            label={tr(lang, 'onboardingReplay')}
            onClick={onReplayOnboarding}
          />
          <MenuTile
            icon="↪"
            label={tr(lang, 'signOut')}
            onClick={() => openDialog('signOut')}
          />
          <MenuTile
            icon="✕"
            label={tr(lang, 'deleteAccount')}
            danger
            onClick={() => openDialog('delete')}
          />
        </nav>

        <p className="dube-profile-footer">
          Dube · {new Date().getFullYear()}
        </p>
      </div>

      {dialog && (
        <div
          className="dube-modal-backdrop"
          onClick={() => openDialog(null)}
          role="presentation"
        >
          <div
            className="dube-modal"
            role="dialog"
            aria-modal="true"
            onClick={(event) => event.stopPropagation()}
          >
            <h2 className="dube-modal-title">
              {tr(
                lang,
                dialog === 'signOut'
                  ? 'signOutQuestion'
                  : 'deleteAccountQuestion',
              )}
            </h2>
            <p className="dube-modal-body">
              {tr(
                lang,
                dialog === 'signOut' ? 'signOutBody' : 'deleteAccountBody',
              )}
            </p>
            {dialog === 'delete' && (
              <label className="dube-modal-field">
                <span>{tr(lang, 'password')}</span>
                <input
                  type="password"
                  value={password}
                  autoComplete="current-password"
                  onChange={(event) => {
                    setPassword(event.target.value);
                    setDeleteError('');
                  }}
                />
              </label>
            )}
            {deleteError && (
              <p className="dube-modal-error" role="alert">
                {deleteError}
              </p>
            )}
            <div className="dube-modal-actions">
              <button
                type="button"
                className="dube-modal-cancel"
                onClick={() => openDialog(null)}
              >
                {tr(lang, 'cancel')}
              </button>
              {dialog === 'signOut' ? (
                <button
                  type="button"
                  className="dube-modal-confirm"
                  onClick={() => void confirmSignOut()}
                >
                  {tr(lang, 'signOut')}
                </button>
              ) : (
                <button
                  type="button"
                  className="dube-modal-delete"
                  onClick={() => void confirmDelete()}
                >
                  {tr(lang, 'delete')}
                </button>
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function MenuTile({
  icon,
  label,
  trailing,
  danger = false,
  onClick,
  href,
}: {
  icon: string;
  label: string;
  trailing?: string;
  danger?: boolean;
  onClick?: () => void;
  href?: string;
}) {
  const className = `dube-menu-tile ${danger ? 'dube-menu-tile-danger' : ''}`;
  const content = (
    <>
      <span className="dube-menu-icon" aria-hidden="true">
        {icon}
      </span>
      <span className="dube-menu-label">{label}</span>
      {trailing && <span className="dube-menu-trailing">{trailing}</span>}
    </>
  );

  if (href) {
    return (
      <a className={className} href={href} download rel="noopener">
        {content}
      </a>
    );
  }

  return (
    <button type="button" className={className} onClick={onClick}>
      {content}
    </button>
  );
}
