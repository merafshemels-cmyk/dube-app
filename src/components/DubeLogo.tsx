type Props = {
  size?: number;
  dark?: boolean;
  showWordmark?: boolean;
};

export function DubeLogo({ size = 44, dark = false, showWordmark = true }: Props) {
  return (
    <div className="dube-logo">
      <img
        src="/assets/images/dube_logo.png"
        width={size}
        height={size}
        alt="dube"
      />
      {showWordmark && (
        <span style={{ fontSize: size * 0.62, color: dark ? '#FFFFFF' : '#022659' }}>
          dube
        </span>
      )}
    </div>
  );
}
