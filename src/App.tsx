import { useEffect, useState } from 'react';
import type { Session } from '@supabase/supabase-js';
import { Dashboard } from './components/Dashboard';
import { Login } from './components/Login';
import { strings, type Lang } from './lib/strings';
import { supabase } from './lib/supabase';

export default function App() {
  const [lang, setLang] = useState<Lang>('en');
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

  if (loading) {
    return <div className="splash">{strings[lang].appName}</div>;
  }

  if (!session) {
    return (
      <Login
        lang={lang}
        onLangChange={setLang}
        onSignedIn={() => {
          void supabase.auth.getSession().then(({ data }) => setSession(data.session));
        }}
      />
    );
  }

  return (
    <Dashboard
      key={session.user.id}
      user={session.user}
      lang={lang}
      onLangChange={setLang}
      onSignOut={() => setSession(null)}
    />
  );
}
