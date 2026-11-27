import { useState, type FormEvent } from 'react';
import type { Lang } from '../lib/strings';
import { strings } from '../lib/strings';
import { isValidPhone, toE164 } from '../lib/phone';
import { supabase } from '../lib/supabase';
import { LanguageToggle } from './LanguageToggle';

type Props = {
  lang: Lang;
  onLangChange: (lang: Lang) => void;
  onSignedIn: () => void;
};

export function Login({ lang, onLangChange, onSignedIn }: Props) {
  const copy = strings[lang];
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [showPassword, setShowPassword] = useState(false);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError('');

    if (!isValidPhone(phone)) {
      setError(copy.invalidPhone);
      return;
    }
    if (!password) {
      setError(copy.required);
      return;
    }

    setBusy(true);
    const { error: authError } = await supabase.auth.signInWithPassword({
      phone: toE164(phone),
      password,
    });
    setBusy(false);

    if (authError) {
      setError(copy.signInFailed);
      return;
    }
    onSignedIn();
  }

  function openBot() {
    window.open('https://t.me/Dubeapp_bot?start=link', '_blank', 'noopener,noreferrer');
  }

  return (
    <div className="auth-shell">
      <div className="auth-card">
        <div className="auth-top">
          <div className="brand-mark">D</div>
          <LanguageToggle lang={lang} onChange={onLangChange} label={copy.language} />
        </div>

        <div className="auth-heading">
          <p className="eyebrow">{copy.tagline}</p>
          <h1>{copy.signInTitle}</h1>
          <p>{copy.signInSubtitle}</p>
        </div>

        <form onSubmit={submit} className="stack">
          <label className="field">
            <span>{copy.phoneNumber}</span>
            <input
              value={phone}
              onChange={(event) => setPhone(event.target.value)}
              inputMode="tel"
              autoComplete="tel"
              placeholder={copy.phoneHint}
              required
            />
          </label>

          <label className="field">
            <span>{copy.password}</span>
            <div className="password-field">
              <input
                value={password}
                onChange={(event) => setPassword(event.target.value)}
                type={showPassword ? 'text' : 'password'}
                autoComplete="current-password"
                required
              />
              <button
                type="button"
                className="ghost-button"
                onClick={() => setShowPassword((value) => !value)}
              >
                {showPassword ? 'Hide' : 'Show'}
              </button>
            </div>
          </label>

          {error && <p className="error-text">{error}</p>}

          <button className="primary-button" type="submit" disabled={busy}>
            {busy ? copy.signingIn : copy.signIn}
          </button>
        </form>

        <button className="secondary-button full" type="button" onClick={openBot}>
          {copy.resetWithTelegram}
        </button>
      </div>
    </div>
  );
}
