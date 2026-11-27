import { useEffect, useRef, useState } from 'react';
import type { DubeLang } from '../lib/dubeStrings';
import { dubeStrings } from '../lib/dubeStrings';

type Props = {
  lang: DubeLang;
  onChange: (lang: DubeLang) => void;
  dark?: boolean;
};

export function DubeLanguageMenu({ lang, onChange, dark = false }: Props) {
  const [open, setOpen] = useState(false);
  const ref = useRef<HTMLDivElement>(null);
  const copy = dubeStrings[lang];

  useEffect(() => {
    function close(event: MouseEvent) {
      if (!ref.current?.contains(event.target as Node)) setOpen(false);
    }
    document.addEventListener('mousedown', close);
    return () => document.removeEventListener('mousedown', close);
  }, []);

  return (
    <div className="dube-language-menu" ref={ref}>
      <button
        type="button"
        className={`language-trigger ${dark ? 'dark' : ''}`}
        onClick={() => setOpen((value) => !value)}
        aria-haspopup="listbox"
        aria-expanded={open}
        aria-label={copy.languageLabel}
        data-language={lang}
      >
        <svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true">
          <path
            fill="currentColor"
            d="M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm6.9 6h-2.6a15.6 15.6 0 0 0-1.3-3.3A8.1 8.1 0 0 1 18.9 8ZM12 4c.8 1 1.5 2.3 1.9 4h-3.8c.4-1.7 1.1-3 1.9-4ZM7.1 5.1A15.6 15.6 0 0 0 5.8 8H3.2a8.1 8.1 0 0 1 3.9-2.9ZM3.1 13a8 8 0 0 1 0-2h3a17 17 0 0 0 0 2h-3Zm.1 3h2.6c.3 1.2.7 2.3 1.3 3.2A8.1 8.1 0 0 1 3.2 16Zm4.6-4.5a15 15 0 0 1 0-2h4.3a15 15 0 0 1 0 2H7.7Zm.1 4.5H5.8a15.6 15.6 0 0 0 1.3 3.3A8.1 8.1 0 0 1 5.8 16Zm4.1 3.9c-.8-1-1.5-2.3-1.9-4h3.8c-.4 1.7-1.1 3-1.9 4Zm2.2-5.9H10a16.6 16.6 0 0 1 0-4h2a16.6 16.6 0 0 1 0 4Zm.6 5.3a15.6 15.6 0 0 0 1.3-3.3h2.6a8.1 8.1 0 0 1-3.9 3.3Zm1.6-5.3a17 17 0 0 0 0-2h3a8 8 0 0 1 0 2h-3Z"
          />
        </svg>
        <span>{copy.languageLabel}</span>
        <svg className="language-caret" viewBox="0 0 16 16" width="14" height="14" aria-hidden="true">
          <path fill="currentColor" d="M4 6h8l-4 4-4-4Z" />
        </svg>
      </button>
      {open && (
        <div className="language-menu-popup" role="listbox">
          {(['en', 'am'] as DubeLang[]).map((code) => (
            <button
              key={code}
              type="button"
              role="option"
              aria-selected={lang === code}
              data-language={code}
              onClick={() => {
                onChange(code);
                setOpen(false);
              }}
            >
              <span>{code === 'en' ? 'English' : 'አማርኛ'}</span>
              {lang === code && <span className="language-check">✓</span>}
            </button>
          ))}
        </div>
      )}
    </div>
  );
}
