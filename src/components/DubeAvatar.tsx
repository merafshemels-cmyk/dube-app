import { initials } from '../lib/dubeFormats';

const PALETTE = ['#004390', '#036E51', '#EE8324', '#0254EC', '#6C5CE7', '#1E8449'];

type Props = {
  name: string;
  size?: number;
  background?: string;
  className?: string;
};

/** Mirrors Flutter's `DubeAvatar`, including its deterministic tint. */
export function DubeAvatar({ name, size = 44, background, className = '' }: Props) {
  const hash = [...name].reduce((sum, char) => (sum + char.charCodeAt(0)) % 997, 0);
  const color = background ?? PALETTE[hash % PALETTE.length];
  return (
    <span
      className={`dube-avatar ${className}`}
      style={{
        width: size,
        height: size,
        background: color,
        fontSize: size * 0.36,
      }}
      aria-hidden="true"
    >
      {initials(name)}
    </span>
  );
}
