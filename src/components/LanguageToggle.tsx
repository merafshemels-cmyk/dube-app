import type { Lang } from '../lib/strings';

type Props = {
  lang: Lang;
  onChange: (lang: Lang) => void;
  label: string;
};

export function LanguageToggle({ lang, onChange, label }: Props) {
  return (
    <div className="lang-toggle" aria-label={label}>
      <button
        type="button"
        className={lang === 'en' ? 'active' : ''}
        onClick={() => onChange('en')}
      >
        EN
      </button>
      <button
        type="button"
        className={lang === 'am' ? 'active' : ''}
        onClick={() => onChange('am')}
      >
        AM
      </button>
    </div>
  );
}
