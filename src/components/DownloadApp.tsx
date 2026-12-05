import type { DubeLang } from '../lib/dubeStrings';

/** Public APK hosted on Supabase Storage. Update this if the release moves. */
export const APP_DOWNLOAD_URL =
  'https://kablxxusmcqavttlcrqr.supabase.co/storage/v1/object/public/app/dube.apk';

export const downloadAppCopy: Record<
  DubeLang,
  { action: string; meta: string; menu: string; label: string }
> = {
  en: {
    action: 'Download',
    meta: 'APK for Android',
    menu: 'Download the app',
    label: 'Download the Dube app for Android',
  },
  am: {
    action: 'አውርድ',
    meta: 'APK ለ Android',
    menu: 'አፕሊኬሽኑን አውርድ',
    label: 'የዱቤ አፕሊኬሽንን ለ Android አውርድ',
  },
};

/**
 * Floating APK download shown on every web page. Pass `aboveNav` when the
 * mobile bottom navigation is on screen so the two do not overlap.
 */
export function DownloadAppFab({
  lang,
  aboveNav = false,
}: {
  lang: DubeLang;
  aboveNav?: boolean;
}) {
  const copy = downloadAppCopy[lang];
  return (
    <a
      className={`app-download-fab ${aboveNav ? 'app-download-fab-above-nav' : ''}`}
      href={APP_DOWNLOAD_URL}
      download
      rel="noopener"
      aria-label={copy.label}
      title={copy.label}
    >
      <span className="app-download-fab-icon" aria-hidden="true">
        <svg
          viewBox="0 0 24 24"
          width="20"
          height="20"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <path d="M12 4v10" />
          <path d="m7.5 10.5 4.5 4.5 4.5-4.5" />
          <path d="M5 20h14" />
        </svg>
      </span>
      <span className="app-download-fab-copy">
        <strong>{copy.action}</strong>
        <span>{copy.meta}</span>
      </span>
    </a>
  );
}
