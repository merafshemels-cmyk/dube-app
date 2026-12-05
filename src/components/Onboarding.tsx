import { useEffect, useMemo, useRef, useState } from 'react';
import { useLottie } from 'lottie-react';
import type { DubeLang } from '../lib/dubeStrings';
import { dubeStrings, onboardingCopy } from '../lib/dubeStrings';
import { DubeLanguageToggle } from './DubeLanguageToggle';
import { DubeLogo } from './DubeLogo';

type Props = {
  lang: DubeLang;
  onLangChange: (lang: DubeLang) => void;
  onFinished: () => void;
};

const animations = ['welcome', 'give_credit', 'record_payment', 'dashboard'];
const COUNT_UP_MS = 1200;
const wholeNumber = new Intl.NumberFormat('en-US', { maximumFractionDigits: 0 });
const decimalNumber = new Intl.NumberFormat('en-US', {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

/** Mirrors DubeFormat.money: whole values drop decimals, moving values keep two. */
function formatMoney(value: number): string {
  const rounded = Math.round(value);
  const isWhole = Math.abs(value - rounded) < 0.005;
  return `ETB ${isWhole ? wholeNumber.format(rounded) : decimalNumber.format(value)}`;
}

function useReducedMotion(): boolean {
  const [reduced, setReduced] = useState(
    () => typeof window !== 'undefined' &&
      window.matchMedia?.('(prefers-reduced-motion: reduce)').matches === true,
  );

  useEffect(() => {
    const query = window.matchMedia?.('(prefers-reduced-motion: reduce)');
    if (!query) return;
    const update = () => setReduced(query.matches);
    if (query.addEventListener) {
      query.addEventListener('change', update);
      return () => query.removeEventListener('change', update);
    }
    query.addListener(update);
    return () => query.removeListener(update);
  }, []);

  return reduced;
}

type AnimatedMoneyProps = {
  from?: number;
  to: number;
  delay?: number;
  reduced: boolean;
  className?: string;
};

function AnimatedMoney({ from = 0, to, delay = 0, reduced, className }: AnimatedMoneyProps) {
  const [value, setValue] = useState(reduced ? to : from);

  useEffect(() => {
    if (reduced) {
      setValue(to);
      return;
    }
    let frame = 0;
    let startedAt: number | null = null;
    const tick = (now: number) => {
      if (startedAt === null) startedAt = now;
      const elapsed = now - startedAt - delay;
      if (elapsed < 0) {
        frame = requestAnimationFrame(tick);
        return;
      }
      const progress = Math.min(1, elapsed / COUNT_UP_MS);
      const eased = 1 - Math.pow(1 - progress, 3);
      setValue(from + (to - from) * eased);
      if (progress < 1) frame = requestAnimationFrame(tick);
    };
    frame = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(frame);
  }, [from, to, delay, reduced]);

  return (
    <strong
      className={className ? `animated-money ${className}` : 'animated-money'}
      data-final-value={to}
      data-count-complete={reduced || value === to ? 'true' : 'false'}
    >
      {formatMoney(value)}
    </strong>
  );
}

type OnboardingLottieProps = {
  src: object;
  page: number;
  reduced: boolean;
};

/**
 * lottie-react respects reduced motion by not autoplaying. That leaves the
 * record-payment trim path at frame 0, where the check is invisible. Seek to
 * Flutter's held frame explicitly, and also settle finished animations on a
 * readable frame so the tick never disappears at the end.
 */
function OnboardingLottie({ src, page, reduced }: OnboardingLottieProps) {
  const [ready, setReady] = useState(false);
  const [complete, setComplete] = useState(false);
  const loop = page === 0 && !reduced;
  const reducedFrame = page === 0 ? 42 : 110;

  const options = useMemo(
    () => ({
      src,
      loop,
      autoplay: !reduced,
      speed: page === 3 ? 40 / 30 : 1,
      subscriptions: {
        ready: () => setReady(true),
        complete: () => setComplete(true),
      },
    }),
    [src, loop, reduced, page],
  );

  const { setDisplayRef, pause, seek } = useLottie(options);

  useEffect(() => {
    if (!ready || !reduced) return;
    pause();
    seek(reducedFrame);
  }, [ready, reduced, reducedFrame, pause, seek]);

  useEffect(() => {
    if (!complete || loop) return;
    pause();
    seek(110);
  }, [complete, loop, pause, seek]);

  // The engine's completion event is not guaranteed when a slide is navigated
  // quickly. Hold the finished frame ourselves so the record-payment tick and
  // dashboard cards are never left on their invisible first frame.
  useEffect(() => {
    if (reduced || loop) return;
    const settleMs = page === 3 ? 3300 : 4300;
    const timer = window.setTimeout(() => {
      pause();
      seek(110);
    }, settleMs);
    return () => window.clearTimeout(timer);
  }, [page, reduced, loop, pause, seek]);

  return <div ref={setDisplayRef} className="onboarding-lottie" />;
}

export function Onboarding({ lang, onLangChange, onFinished }: Props) {
  const copy = dubeStrings[lang];
  const text = onboardingCopy[lang];
  const scrollHint = lang === 'am' ? 'ለመቀጠል ይሸብልሉ' : 'Scroll to continue';
  const [page, setPage] = useState(0);
  const [visited, setVisited] = useState<number[]>([0]);
  const [data, setData] = useState<object[]>([]);
  const reduced = useReducedMotion();
  const scrollerRef = useRef<HTMLDivElement>(null);
  const slideRefs = useRef<Array<HTMLElement | null>>([]);

  useEffect(() => {
    let active = true;
    void Promise.all(
      animations.map(async (name) => {
        const response = await fetch(`/assets/animations/${name}.json`);
        return (await response.json()) as object;
      }),
    ).then((loaded) => {
      if (active) setData(loaded);
    });
    return () => {
      active = false;
    };
  }, []);

  // Follow the scroll position so the illustration and progress dots stay in sync.
  useEffect(() => {
    const root = scrollerRef.current;
    if (!root) return;
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (!entry.isIntersecting) continue;
          const index = Number((entry.target as HTMLElement).dataset.index);
          if (Number.isNaN(index)) continue;
          setPage(index);
          // Keep a slide's figures mounted once seen so their count-up only
          // plays when it first scrolls into view.
          setVisited((seen) => (seen.includes(index) ? seen : [...seen, index]));
        }
      },
      { root, rootMargin: '-45% 0px -45% 0px', threshold: 0 },
    );
    for (const slide of slideRefs.current) {
      if (slide) observer.observe(slide);
    }
    return () => observer.disconnect();
  }, []);

  // Move one full page per wheel gesture on desktop, with a quick ease, so the
  // story always lands on a slide instead of stopping halfway. Touch, keyboard
  // and reduced-motion users keep native scrolling.
  useEffect(() => {
    const root = scrollerRef.current;
    if (!root) return;
    if (!window.matchMedia?.('(pointer: fine)').matches) return;
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return;

    const DURATION = 380;
    const GESTURE_GAP = 80;
    const MIN_DELTA = 10;

    const maxScroll = () => root.scrollHeight - root.clientHeight;
    const slideOffsets = () =>
      slideRefs.current.map((slide) => {
        if (!slide) return 0;
        return (
          slide.getBoundingClientRect().top -
          root.getBoundingClientRect().top +
          root.scrollTop
        );
      });

    let frame = 0;
    let locked = false;
    let gestureDelta = 0;
    let gestureTriggered = false;
    let lastWheelAt = 0;

    const goToPage = (direction: number) => {
      const offsets = slideOffsets();
      if (!offsets.length) return;
      let closest = 0;
      for (let i = 1; i < offsets.length; i += 1) {
        if (
          Math.abs(offsets[i] - root.scrollTop) <
          Math.abs(offsets[closest] - root.scrollTop)
        ) {
          closest = i;
        }
      }
      const nextIndex = Math.max(
        0,
        Math.min(closest + direction, offsets.length - 1),
      );
      const start = root.scrollTop;
      const end = Math.max(0, Math.min(offsets[nextIndex], maxScroll()));
      if (Math.abs(end - start) < 1) return;

      locked = true;
      const startedAt = performance.now();
      const step = (now: number) => {
        const progress = Math.min(1, (now - startedAt) / DURATION);
        const eased = 1 - (1 - progress) ** 3;
        root.scrollTop = start + (end - start) * eased;
        if (progress < 1) {
          frame = requestAnimationFrame(step);
        } else {
          root.scrollTop = end;
          frame = 0;
          locked = false;
        }
      };
      frame = requestAnimationFrame(step);
    };

    const onWheel = (event: WheelEvent) => {
      if (!event.deltaY || event.ctrlKey || event.deltaMode !== 0) return;
      event.preventDefault();
      const now = performance.now();
      if (now - lastWheelAt > GESTURE_GAP) {
        gestureDelta = 0;
        gestureTriggered = false;
      }
      lastWheelAt = now;
      if (locked || gestureTriggered) return;
      gestureDelta += event.deltaY;
      if (Math.abs(gestureDelta) < MIN_DELTA) return;
      gestureTriggered = true;
      goToPage(gestureDelta > 0 ? 1 : -1);
    };

    root.style.scrollSnapType = 'none';
    root.addEventListener('wheel', onWheel, { passive: false });
    return () => {
      root.style.scrollSnapType = '';
      root.removeEventListener('wheel', onWheel);
      if (frame) cancelAnimationFrame(frame);
    };
  }, []);

  function finish() {
    localStorage.setItem('dube_onboarding_completed_v1', 'true');
    onFinished();
  }

  function goTo(index: number) {
    slideRefs.current[index]?.scrollIntoView({
      behavior: reduced ? 'auto' : 'smooth',
      block: 'start',
    });
    setPage(index);
  }

  return (
    <div className="onboarding-screen">
      <div className="backdrop-glow" aria-hidden="true" />
      <div className="onboarding-top">
        <DubeLogo dark size={30} />
        <div className="onboarding-top-actions">
          <DubeLanguageToggle lang={lang} onChange={onLangChange} dark />
          {page < 3 && (
            <button type="button" className="skip-button" onClick={finish}>
              {copy.onboardingSkip}
            </button>
          )}
        </div>
      </div>

      <div className="onboarding-scroll" ref={scrollerRef}>
        <div className="onboarding-slides">
          {animations.map((name, index) => {
            const seen = visited.includes(index);
            return (
              <section
                key={name}
                className={`onboarding-slide ${index === page ? 'is-active' : ''}`}
                data-index={index}
                ref={(node) => {
                  slideRefs.current[index] = node;
                }}
              >
                <div className="onboarding-stage">
                  <div className="onboarding-art">
                    <div className="onboarding-scene">
                      {data[index] && index === page && (
                        <OnboardingLottie
                          key={index}
                          src={data[index]}
                          page={index}
                          reduced={reduced}
                        />
                      )}
                      {seen && index === 0 && (
                        <div className="onboarding-pop-cards">
                          <span className="pop-card blue slide-detail stagger-0">
                            {copy.creditSales}
                          </span>
                          <span className="pop-card green slide-detail stagger-1">
                            {copy.paymentsReceived}
                          </span>
                          <span className="pop-card orange slide-detail stagger-2">
                            {copy.reportsTitle}
                          </span>
                        </div>
                      )}
                      {seen && index === 1 && (
                        <div className="credit-slip">
                          <div className="slide-detail stagger-0">
                            <span>{copy.onboardingItemOne}</span>
                            <AnimatedMoney to={350} delay={140} reduced={reduced} />
                          </div>
                          <div className="slide-detail stagger-1">
                            <span>{copy.onboardingItemTwo}</span>
                            <AnimatedMoney to={550} delay={280} reduced={reduced} />
                          </div>
                          <div className="credit-slip-total slide-detail stagger-2">
                            <span>{copy.totalPrice}</span>
                            <AnimatedMoney to={1400} delay={420} reduced={reduced} />
                          </div>
                        </div>
                      )}
                      {seen && index === 2 && (
                        <div className="payment-notice">
                          <div className="slide-detail stagger-0">
                            <span>{copy.outstandingBalance}</span>
                            <AnimatedMoney to={2400} delay={140} reduced={reduced} />
                          </div>
                          <div className="payment-notice-after slide-detail stagger-1">
                            <span>{copy.onboardingAfterLabel}</span>
                            <AnimatedMoney from={2400} to={400} delay={280} reduced={reduced} />
                          </div>
                        </div>
                      )}
                      {seen && index === 3 && (
                        <div className="dashboard-metrics">
                          <div className="dashboard-metric metric-credit slide-detail stagger-0">
                            <AnimatedMoney to={12800} delay={200} reduced={reduced} />
                            <span>{copy.creditSales}</span>
                          </div>
                          <div className="dashboard-metric metric-customers slide-detail stagger-1">
                            <AnimatedMoney to={24} delay={340} reduced={reduced} />
                            <span>{copy.customersOwing}</span>
                          </div>
                          <div className="dashboard-metric metric-payments slide-detail stagger-2">
                            <AnimatedMoney to={8600} delay={480} reduced={reduced} />
                            <span>{copy.paymentsReceived}</span>
                          </div>
                        </div>
                      )}
                    </div>
                  </div>
    
                  <div
                    className={`onboarding-copy ${index === 0 ? 'welcome' : ''} ${
                      index === 3 ? 'with-privacy' : ''
                    }`}
                  >
                    <h1>{text.titles[index]}</h1>
                    <p>{text.bodies[index]}</p>
                    {index === 3 && (
                      <div className="privacy-note">
                        <strong>{copy.onboardingPrivacyTitle}</strong>
                        <span>{copy.onboardingPrivacyBody}</span>
                      </div>
                    )}
                  </div>
    
                  {index === 0 && (
                    <div className="onboarding-scroll-hint" aria-hidden="true">
                      <span className="onboarding-scroll-hint-chevron">↓</span>
                      <span>{scrollHint}</span>
                    </div>
                  )}
                </div>
    
                {index === animations.length - 1 && (
                  <div className="onboarding-actions onboarding-final">
                    <button type="button" className="dube-primary onboarding-next" onClick={finish}>
                      {copy.onboardingGetStarted}
                    </button>
                  </div>
                )}
              </section>
            );
          })}
        </div>
      </div>

      <div className="onboarding-progress">
        <div className="page-dots">
          {animations.map((name, index) => (
            <button
              key={name}
              type="button"
              className={index === page ? 'active' : ''}
              aria-label={`Go to slide ${index + 1}`}
              aria-current={index === page ? 'true' : undefined}
              onClick={() => goTo(index)}
            />
          ))}
        </div>
      </div>
    </div>
  );
}
