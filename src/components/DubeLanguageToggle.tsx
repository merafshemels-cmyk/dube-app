import type { DubeLang } from '../lib/dubeStrings';

type Props = {
  lang: DubeLang;
  onChange: (lang: DubeLang) => void;
  dark?: boolean;
};

const LANGUAGES: Array<{ value: DubeLang; label: string }> = [
  { value: 'en', label: 'English' },
  { value: 'am', label: 'አማርኛ' },
];

/** Mirrors Flutter's `DubeLanguageToggle`: both languages are always visible. */
export function DubeLanguageToggle({ lang, onChange, dark = false }: Props) {
  return (
    <div className={`dube-language-toggle ${dark ? 'dube-language-toggle-dark' : ''}`} role="group">
      {LANGUAGES.map(({ value, label }) => {
        const selected = lang === value;
        return (
          <button
            key={value}
            type="button"
            className={`dube-language-segment ${selected ? 'is-selected' : ''}`}
            aria-pressed={selected}
            disabled={selected}
            onClick={() => onChange(value)}
          >
            {label}
          </button>
        );
      })}
    </div>
  );
}
