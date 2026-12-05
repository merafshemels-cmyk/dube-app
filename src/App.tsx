import { useEffect, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { ShopkeeperShell } from './components/ShopkeeperShell';
import { DownloadAppFab } from './components/DownloadApp';
import { Login } from './components/Login';
import { Onboarding } from './components/Onboarding';
import type { DubeLang } from './lib/dubeStrings';
import {
  FLUTTER_LANGUAGE_KEY,
  LANGUAGE_KEY,
  LEGACY_LANGUAGE_KEY,
  ONBOARDING_KEY,
} from './lib/dubeStrings';
import { supabase } from './lib/supabase';

function storedLanguage(): DubeLang {
  try {
    const saved =
      localStorage.getItem(LANGUAGE_KEY) ??
      localStorage.getItem(LEGACY_LANGUAGE_KEY) ??
      localStorage.getItem(FLUTTER_LANGUAGE_KEY);
    return saved === 'am' ? 'am' : 'en';
  } catch {
    return 'en';
  }
}

function onboardingDone(): boolean {
  try {
    return localStorage.getItem(ONBOARDING_KEY) === 'true';
  } catch {
    return false;
  }
}

export default function App() {
  const [lang, setLang] = useState<DubeLang>(storedLanguage);
  const [introDone, setIntroDone] = useState(onboardingDone);
  const [session, setSession] = useState<Session | null>(null);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let active = true;
    void supabase.auth.getSession().then(({ data }) => {
      if (!active) return;
      setSession(data.session);
      setLoading(false);
    });

    const { data: auth } = supabase.auth.onAuthStateChange((_event, next) => {
      setSession(next);
    });

    return () => {
      active = false;
      auth.subscription.unsubscribe();
    };
  }, []);

  useEffect(() => {
    function syncLanguage(event: StorageEvent) {
      if (
        event.key !== LANGUAGE_KEY &&
        event.key !== LEGACY_LANGUAGE_KEY &&
        event.key !== FLUTTER_LANGUAGE_KEY
      ) {
        return;
      }
      setLang(event.newValue === 'am' ? 'am' : 'en');
    }
    window.addEventListener('storage', syncLanguage);
    return () => window.removeEventListener('storage', syncLanguage);
  }, []);

  function changeLanguage(next: DubeLang) {
    setLang(next);
    try {
      localStorage.setItem(LANGUAGE_KEY, next);
      // Keep the Flutter web preference aligned when both apps share an origin.
      localStorage.setItem(FLUTTER_LANGUAGE_KEY, next);
    } catch {
      // Language simply won't survive a restart in private browsing.
    }
  }

  if (loading) {
    return <div className="dube-splash"><span>dube</span></div>;
  }

  const screen = !introDone ? (
    <Onboarding
      lang={lang}
      onLangChange={changeLanguage}
      onFinished={() => setIntroDone(true)}
    />
  ) : !session ? (
    <Login
      lang={lang}
      onLangChange={changeLanguage}
      onSignedIn={() => {
        void supabase.auth.getSession().then(({ data }) => setSession(data.session));
      }}
    />
  ) : (
    <ShopkeeperShell
      key={session.user.id}
      user={session.user}
      lang={lang}
      onLangChange={changeLanguage}
      onSignOut={() => setSession(null)}
      onReplayOnboarding={() => setIntroDone(false)}
    />
  );

  return (
    <>
      {screen}
      <DownloadAppFab lang={lang} aboveNav={introDone && Boolean(session)} />
    </>
  );
}
