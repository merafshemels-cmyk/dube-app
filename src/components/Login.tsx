import { useState, type FormEvent } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { dubeStrings } from '../lib/dubeStrings';
import { isValidPhone, toE164 } from '../lib/phone';
import { supabase } from '../lib/supabase';
import { DubeLanguageToggle } from './DubeLanguageToggle';
import { DubeLogo } from './DubeLogo';

type Props = {
  lang: DubeLang;
  onLangChange: (lang: DubeLang) => void;
  onSignedIn: () => void;
};

type Mode = 'signIn' | 'register';

export function Login({ lang, onLangChange, onSignedIn }: Props) {
  const copy = dubeStrings[lang];
  const [mode, setMode] = useState<Mode>('signIn');
  const [name, setName] = useState('');
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');

  function validatePhone(): string {
    if (!phone.trim()) return copy.errEnterPhone;
    if (!isValidPhone(phone)) return copy.errValidPhone;
    return '';
  }

  function validatePassword(): string {
    if (!password) return copy.errEnterPassword;
    if (!/^\d{6}$/.test(password)) return copy.errPasswordSixDigits;
    return '';
  }

  async function signIn(event: FormEvent) {
    event.preventDefault();
    setError('');
    const problem = validatePhone() || validatePassword();
    if (problem) {
      setError(problem);
      return;
    }
    setBusy(true);
    const { error: authError } = await supabase.auth.signInWithPassword({
      phone: toE164(phone),
      password,
    });
    setBusy(false);
    if (authError) {
      setError(
        authError.message.toLowerCase().includes('invalid')
          ? copy.errInvalidCredentials
          : copy.errSignInFailed,
      );
      return;
    }
    onSignedIn();
  }

  async function register(event: FormEvent) {
    event.preventDefault();
    setError('');
    if (!name.trim()) {
      setError(copy.errEnterName);
      return;
    }
    const problem = validatePhone() || validatePassword();
    if (problem) {
      setError(problem);
      return;
    }
    if (confirm !== password) {
      setError(copy.errPasswordsMismatch);
      return;
    }
    setBusy(true);
    const { error: authError } = await supabase.auth.signUp({
      phone: toE164(phone),
      password,
      options: { data: { full_name: name.trim() } },
    });
    setBusy(false);
    if (authError) {
      setError(
        authError.message.toLowerCase().includes('already')
          ? copy.errAlreadyRegistered
          : copy.errCreateFailed,
      );
      return;
    }
    setMode('signIn');
  }

  function openBot() {
    window.open('https://t.me/Dubeapp_bot?start=link', '_blank', 'noopener,noreferrer');
  }

  return (
    <div className={`auth-screen ${mode === 'register' ? 'register-mode' : ''}`}>
      {mode === 'signIn' && (
        <header className="auth-hero">
          <div className="auth-hero-top">
            <DubeLanguageToggle lang={lang} onChange={onLangChange} dark />
          </div>
          <DubeLogo dark size={44} />
          <p>{copy.loginTagline}</p>
        </header>
      )}

      <main className={mode === 'signIn' ? 'auth-body' : 'register-body'}>
        {mode === 'signIn' ? (
          <form className="dube-form" onSubmit={(event) => void signIn(event)}>
            <h1>{copy.loginTitle}</h1>
            <p className="auth-subtitle">{copy.loginSubtitle}</p>

            <label className="dube-field">
              <span>{copy.phoneNumber}</span>
              <div className="dube-input-wrap">
                <svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true">
                  <path fill="currentColor" d="M6.6 10.8a15.5 15.5 0 0 0 6.6 6.6l2.2-2.2a1 1 0 0 1 1-.25c1.1.37 2.3.57 3.6.57a1 1 0 0 1 1 1V20a1 1 0 0 1-1 1A17 17 0 0 1 3 4a1 1 0 0 1 1-1h3.5a1 1 0 0 1 1 1c0 1.3.2 2.5.57 3.6a1 1 0 0 1-.25 1l-2.22 2.2Z" />
                </svg>
                <input
                  value={phone}
                  onChange={(event) => setPhone(event.target.value)}
                  inputMode="tel"
                  autoComplete="tel"
                  placeholder={copy.phoneHint}
                />
              </div>
              <small>{copy.loginPhoneHelp}</small>
            </label>

            <label className="dube-field">
              <span>{copy.password}</span>
              <div className="dube-input-wrap">
                <svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true">
                  <path fill="currentColor" d="M12 2a5 5 0 0 0-5 5v3H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8a2 2 0 0 0-2-2h-1V7a5 5 0 0 0-5-5Zm-3 5a3 3 0 0 1 6 0v3H9V7Z" />
                </svg>
                <input
                  type="password"
                  value={password}
                  onChange={(event) => setPassword(event.target.value.replace(/\D/g, '').slice(0, 6))}
                  inputMode="numeric"
                  autoComplete="current-password"
                  placeholder={copy.passwordHint}
                />
              </div>
            </label>

            <div className="auth-link-row">
              <button type="button" className="text-button" onClick={openBot}>
                {copy.forgotPassword}
              </button>
            </div>

            {error && <p className="auth-error">{error}</p>}

            <button type="submit" className="dube-primary" disabled={busy}>
              {busy ? copy.signingIn : copy.signIn}
            </button>

            <div className="auth-footer-row">
              <span>{copy.newToDube}</span>
              <button type="button" className="text-button" onClick={() => setMode('register')}>
                {copy.register}
              </button>
            </div>
          </form>
        ) : (
          <form className="dube-form" onSubmit={(event) => void register(event)}>
            <div className="register-app-bar">
              <button type="button" className="text-button" onClick={() => setMode('signIn')}>
                ← {copy.onboardingBack}
              </button>
              <strong>{copy.registerTitle}</strong>
              <DubeLanguageToggle lang={lang} onChange={onLangChange} />
            </div>
            <div className="register-intro">
              <div className="register-badge">S</div>
              <h1>{copy.registerHeading}</h1>
            </div>

            <label className="dube-field">
              <span>{copy.yourName}</span>
              <input
                value={name}
                onChange={(event) => setName(event.target.value)}
                placeholder={copy.yourNameHint}
              />
            </label>

            <label className="dube-field">
              <span>{copy.phoneNumber}</span>
              <input
                value={phone}
                onChange={(event) => setPhone(event.target.value)}
                inputMode="tel"
                placeholder={copy.phoneHint}
              />
            </label>

            <label className="dube-field">
              <span>{copy.password}</span>
              <input
                type="password"
                value={password}
                onChange={(event) => setPassword(event.target.value.replace(/\D/g, '').slice(0, 6))}
                inputMode="numeric"
                placeholder={copy.passwordHint}
              />
            </label>

            <label className="dube-field">
              <span>{copy.confirmPassword}</span>
              <input
                type="password"
                value={confirm}
                onChange={(event) => setConfirm(event.target.value.replace(/\D/g, '').slice(0, 6))}
                inputMode="numeric"
                placeholder={copy.passwordHint}
              />
            </label>

            {error && <p className="auth-error">{error}</p>}

            <button type="submit" className="dube-primary" disabled={busy}>
              {busy ? copy.signingIn : copy.register}
            </button>

            <p className="auth-note">{copy.registerSignInNote}</p>
          </form>
        )}
      </main>
    </div>
  );
}
