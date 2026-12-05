import type { DubeLang } from '../lib/dubeStrings';

/** Public APK hosted on Supabase Storage. Update this if the release moves. */
export const APP_DOWNLOAD_URL =
  'https://kablxxusmcqavttlcrqr.supabase.co/storage/v1/object/public/app/dube.apk';

export const downloadAppCopy: Record<
  DubeLang,
  { menu: string; tip: string; label: string }
> = {
  en: {
    menu: 'Download the app',
    tip: 'Download APK',
    label: 'Download the Dube app for Android',
  },
  am: {
    menu: 'አፕሊኬሽኑን አውርድ',
    tip: 'APK አውርድ',
    label: 'የዱቤ አፕሊኬሽንን ለ Android አውርድ',
  },
};

/**
 * Floating app icon shown on every web page. Pass `aboveNav` when the mobile
 * bottom navigation is on screen so the two do not overlap.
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
      <img
        className="app-download-fab-logo"
        src="/assets/images/dube_logo.png"
        width={54}
        height={54}
        alt=""
      />
      <span className="app-download-fab-badge" aria-hidden="true">
        <svg
          viewBox="0 0 24 24"
          width="14"
          height="14"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.6"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <path d="M12 4v10" />
          <path d="m7.5 10.5 4.5 4.5 4.5-4.5" />
          <path d="M5 20h14" />
        </svg>
      </span>
      <span className="app-download-fab-tip">{copy.tip}</span>
    </a>
  );
}
