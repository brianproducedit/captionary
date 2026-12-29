import React, { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';
import { publicConfig } from '../config/public';

type UpgradeTier = 'pass24h' | 'pass30d' | 'pass365d';

interface PlanOption {
  id: UpgradeTier;
  name: string;
  priceLabel: string;
  cadence: string;
  badge?: string;
  description: string;
  features: string[];
}

const PLANS: PlanOption[] = [
  {
    id: 'pass24h',
    name: '24-Hour Pass',
    priceLabel: '$0.99',
    cadence: '24 hours from activation',
    description: 'Ideal for a single project or quick batch of videos.',
    features: [
      '90 min Cloud AI Whisper Large v3 Turbo',
      'Watermark-free 1080p by default · up to 4K if source permits',
      'Unlimited on-device Whisper fallback',
    ],
  },
  {
    id: 'pass30d',
    name: '30-Day Creator Pass',
    priceLabel: '$3.99',
    cadence: '30 days · manual renewal',
    badge: 'Most Popular',
    description: 'Built for regular short-form and YouTube creators.',
    features: [
      '300 min (5 hrs) Cloud AI / 30 days',
      '45 min/day burst cap · watermark-free 1080p, up to 4K if source permits',
      'Includes Recovery Key for phone swaps',
    ],
  },
  {
    id: 'pass365d',
    name: '365-Day Cloud Pro',
    priceLabel: '$19.99',
    cadence: '365 days · manual renewal',
    badge: 'Best Value',
    description: 'Full-year access at 58% off monthly passes.',
    features: [
      '600 min/mo (10 hrs/mo) Cloud AI',
      '60 min/day burst cap · watermark-free 1080p, up to 4K if source permits',
      'Includes Recovery Key for phone swaps',
    ],
  },
];

function parseInitialTier(raw: string | null): UpgradeTier {
  if (raw === 'pass24h') return 'pass24h';
  if (raw === 'pass365d' || raw === 'creatorPro') return 'pass365d';
  return 'pass30d';
}

export const UpgradePage: React.FC = () => {
  const [searchParams] = useSearchParams();
  const isOnline = typeof navigator === 'undefined' ? true : navigator.onLine;

  const [selectedTier, setSelectedTier] = useState<UpgradeTier>(() =>
    parseInitialTier(searchParams.get('tier')),
  );
  const [deviceId, setDeviceId] = useState<string>(
    () => searchParams.get('deviceId')?.trim() ?? '',
  );
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const isCancelled =
    searchParams.get('status') === 'cancelled' ||
    searchParams.get('cancelled') === '1';

  const handleCheckout = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);

    const trimmedDeviceId = deviceId.trim();
    if (trimmedDeviceId.length < 8) {
      setError(
        'Enter your Device ID from the Captionary app (Upgrade Pro screen).',
      );
      return;
    }

    if (!isOnline) {
      setError('You appear to be offline. Connect to the internet to continue.');
      return;
    }

    setSubmitting(true);
    try {
      const response = await fetch(
        `${publicConfig.apiBaseUrl}/api/checkout/create`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            tier: selectedTier,
            deviceId: trimmedDeviceId,
            currency: 'usd',
          }),
        },
      );

      const data = (await response.json().catch(() => ({}))) as {
        ok?: boolean;
        orderRef?: string;
        claimToken?: string;
        checkoutUrl?: string;
        error?: string;
      };

      if (!response.ok || !data.ok || !data.checkoutUrl) {
        setError(
          data.error ||
            `Could not start Payonify checkout (HTTP ${response.status}).`,
        );
        return;
      }

      if (!data.orderRef || !data.claimToken) {
        setError(
          'The checkout API did not return a secure confirmation token. No payment was submitted.',
        );
        return;
      }

      const storageKey = `captionary_claim_${data.orderRef}`;
      try {
        window.localStorage.setItem(storageKey, data.claimToken);
      } catch {
        try {
          window.sessionStorage.setItem(storageKey, data.claimToken);
        } catch {
          setError(
            'This browser is blocking checkout storage. Allow site storage and retry; no payment was submitted.',
          );
          return;
        }
      }

      window.location.assign(data.checkoutUrl);
    } catch {
      setError('Network error while contacting the Captionary checkout API.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div
      className="relative isolate max-w-7xl mx-auto space-y-12 pb-[var(--spacing-space-3xl)] pt-6 sm:space-y-16 sm:pt-10"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <section
        aria-labelledby="upgrade-heading"
        className="grid gap-8 overflow-hidden rounded-[1.75rem] border p-5 sm:p-8 lg:grid-cols-[1.05fr_0.95fr] lg:items-center lg:p-12"
        style={{
          backgroundColor: 'var(--color-surface-container-lowest)',
          backgroundImage:
            'radial-gradient(circle at 85% 12%, rgba(134, 3, 156, 0.2), transparent 34%), radial-gradient(circle at 8% 85%, rgba(33, 150, 243, 0.14), transparent 38%)',
          borderColor: 'rgba(137, 145, 157, 0.24)',
          boxShadow: '0 24px 80px rgba(0, 0, 0, 0.3)',
        }}
      >
        <div className="relative z-10">
          <div
            className="mb-5 inline-flex items-center gap-2 rounded-full border px-3.5 py-2 text-[10px] font-semibold uppercase tracking-[0.14em] sm:text-xs"
            style={{
              backgroundColor: 'rgba(28, 27, 27, 0.82)',
              borderColor: 'rgba(158, 202, 255, 0.2)',
              color: 'var(--color-primary)',
            }}
          >
            <MaterialIcon icon="bolt" className="text-base" />
            Optional Cloud AI · One-time USD passes
          </div>
          <h1
            id="upgrade-heading"
            className="max-w-[13ch] text-[clamp(2.5rem,5.6vw,4.5rem)] font-bold leading-[1.04] tracking-[-0.05em]"
            style={{
              fontFamily: 'var(--font-display)',
              color: 'var(--color-on-surface)',
            }}
          >
            More room for{' '}
            <span
              className="bg-clip-text text-transparent"
              style={{
                backgroundImage:
                  'linear-gradient(100deg, var(--color-primary), #d5b3ff 55%, var(--color-secondary))',
              }}
            >
              better captions.
            </span>
          </h1>
          <p
            className="mt-5 max-w-xl text-sm leading-relaxed sm:text-base"
            style={{ color: 'var(--color-on-surface-variant)' }}
          >
            Choose a pass for Cloud AI transcription and clean exports. Keep
            using on-device Whisper for free, with no automatic renewals.
          </p>
          <div className="mt-6 flex flex-wrap gap-x-5 gap-y-2 text-xs">
            {[
              ['lock', 'Accountless activation'],
              ['key', 'Recovery key included'],
              ['payments', 'Hosted Payonify checkout'],
            ].map(([icon, label]) => (
              <span
                key={label}
                className="inline-flex items-center gap-1.5"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                <MaterialIcon
                  icon={icon}
                  className="text-base"
                  style={{ color: 'var(--color-tertiary)' }}
                />
                {label}
              </span>
            ))}
          </div>
        </div>

        <div
          className="relative mx-auto w-full max-w-[34rem] rounded-2xl border p-5 sm:p-6 lg:justify-self-end"
          style={{
            backgroundColor: 'rgba(20, 20, 20, 0.9)',
            borderColor: 'rgba(191, 199, 212, 0.16)',
            boxShadow: '0 20px 60px rgba(0, 0, 0, 0.32)',
          }}
        >
          <div className="flex items-start justify-between gap-4">
            <div>
              <p
                className="text-[10px] font-semibold uppercase tracking-[0.16em]"
                style={{ color: 'var(--color-primary)' }}
              >
                The long-haul pass
              </p>
              <p
                className="mt-3 text-3xl font-bold tracking-tight sm:text-4xl"
                style={{ fontFamily: 'var(--font-display)' }}
              >
                $19.99{' '}
                <span
                  className="text-sm font-medium"
                  style={{ color: 'var(--color-on-surface-variant)' }}
                >
                  USD / year
                </span>
              </p>
              <p
                className="mt-1 text-xs"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                One payment · manual renewal
              </p>
            </div>
            <div
              className="flex h-11 w-11 shrink-0 items-center justify-center rounded-2xl"
              style={{
                backgroundImage:
                  'linear-gradient(135deg, var(--color-primary-container), var(--color-secondary-container))',
                color: '#ffffff',
              }}
            >
              <MaterialIcon icon="auto_awesome" className="text-2xl" />
            </div>
          </div>
          <div
            className="my-5 h-px"
            style={{
              backgroundImage:
                'linear-gradient(to right, rgba(158, 202, 255, 0.38), rgba(191, 199, 212, 0.08))',
            }}
          />
          <div className="grid grid-cols-3 gap-2">
            {[
              ['600 min', 'Cloud AI / month'],
              ['60 min', 'daily burst cap'],
              ['365 days', 'from activation'],
            ].map(([value, label]) => (
              <div
                key={label}
                className="rounded-xl border p-3"
                style={{
                  backgroundColor: 'var(--color-surface-container-low)',
                  borderColor: 'rgba(137, 145, 157, 0.16)',
                }}
              >
                <p className="text-sm font-bold sm:text-base">{value}</p>
                <p
                  className="mt-1 text-[10px] leading-snug"
                  style={{ color: 'var(--color-on-surface-variant)' }}
                >
                  {label}
                </p>
              </div>
            ))}
          </div>
          <p
            className="mt-4 flex items-start gap-2 text-xs leading-relaxed"
            style={{ color: 'var(--color-on-surface-variant)' }}
          >
            <MaterialIcon
              icon="info"
              className="mt-0.5 text-base"
              style={{ color: 'var(--color-attention-yellow)' }}
            />
            Allowances vary by pass. All access starts when you redeem its Sync
            Code in the app.
          </p>
        </div>
      </section>

      {isCancelled ? (
        <div
          role="status"
          className="flex items-center gap-3 rounded-2xl border p-4"
          style={{
            backgroundColor: 'rgba(255, 193, 7, 0.12)',
            borderColor: 'rgba(255, 193, 7, 0.3)',
            color: 'var(--color-attention-yellow)',
          }}
        >
          <MaterialIcon icon="info" className="shrink-0 text-xl" />
          <span className="text-sm">
            Checkout was cancelled. Choose a plan below whenever you are ready.
          </span>
        </div>
      ) : null}

      <form onSubmit={handleCheckout} className="space-y-10">
        <section aria-labelledby="choose-pass-heading">
          <div className="mb-5 flex flex-col gap-2 sm:mb-6 sm:flex-row sm:items-end sm:justify-between">
            <div>
              <p
                className="text-xs font-semibold uppercase tracking-[0.16em]"
                style={{ color: 'var(--color-secondary)' }}
              >
                Pick your access window
              </p>
              <h2
                id="choose-pass-heading"
                className="mt-2 text-2xl font-semibold tracking-tight sm:text-3xl"
                style={{ fontFamily: 'var(--font-display)' }}
              >
                One pass, no surprise renewals
              </h2>
            </div>
            <p
              className="text-xs sm:text-right"
              style={{ color: 'var(--color-on-surface-variant)' }}
            >
              USD pricing · Pay once · Renew only when you choose
            </p>
          </div>

          <div className="grid items-start grid-cols-1 gap-4 md:grid-cols-2 xl:grid-cols-3">
          {PLANS.map((plan) => {
            const isSelected = selectedTier === plan.id;
            return (
              <article
                key={plan.id}
                aria-labelledby={`upgrade-plan-${plan.id}`}
                className={`group relative flex min-h-full flex-col justify-between overflow-hidden rounded-2xl border p-5 sm:p-6 ${
                  isSelected
                    ? 'ring-1 ring-[var(--color-primary)] md:col-span-2 md:grid md:grid-cols-[minmax(0,0.9fr)_minmax(0,1.1fr)] md:grid-rows-[auto_1fr] md:gap-6 xl:col-span-2'
                    : 'hover:border-white/30'
                }`}
                style={{
                  backgroundColor: isSelected
                    ? 'rgba(33, 150, 243, 0.1)'
                    : 'var(--color-surface-container-low)',
                  borderColor: isSelected
                    ? 'rgba(158, 202, 255, 0.62)'
                    : 'rgba(137, 145, 157, 0.22)',
                  boxShadow: isSelected
                    ? '0 16px 48px rgba(33, 150, 243, 0.1)'
                    : undefined,
                }}
              >
                {isSelected ? (
                  <span
                    className="absolute inset-x-0 top-0 h-1"
                    style={{
                      backgroundImage:
                        'linear-gradient(to right, var(--color-primary-container), var(--color-secondary))',
                    }}
                  />
                ) : null}
                <div className="min-w-0 md:col-start-1 md:row-start-1">
                  <div className="mb-5 flex items-start justify-between gap-2">
                    <div>
                      <h3
                        id={`upgrade-plan-${plan.id}`}
                        className="text-lg font-semibold"
                        style={{ fontFamily: 'var(--font-display)' }}
                      >
                        {plan.name}
                      </h3>
                      <p
                        className="mt-1 text-xs"
                        style={{ color: 'var(--color-on-surface-variant)' }}
                      >
                        {plan.cadence}
                      </p>
                    </div>
                    {plan.badge ? (
                      <span
                        className="shrink-0 rounded-full border px-2.5 py-1 text-[10px] font-semibold"
                        style={{
                          backgroundColor: 'rgba(158, 202, 255, 0.1)',
                          borderColor: 'rgba(158, 202, 255, 0.2)',
                          color: 'var(--color-primary)',
                        }}
                      >
                        {plan.badge}
                      </span>
                    ) : null}
                  </div>

                  <div className="mb-3 flex items-baseline gap-1.5">
                    <span
                      className="text-4xl font-bold tracking-tight"
                      style={{
                        fontFamily: 'var(--font-display)',
                        color: isSelected
                          ? 'var(--color-primary)'
                          : 'var(--color-on-surface)',
                      }}
                    >
                      {plan.priceLabel}
                    </span>
                    <span
                      className="text-xs"
                      style={{ color: 'var(--color-on-surface-variant)' }}
                    >
                      USD
                    </span>
                  </div>

                  <p
                    className="mb-5 min-h-10 text-sm leading-relaxed"
                    style={{ color: 'var(--color-on-surface-variant)' }}
                  >
                    {plan.description}
                  </p>
                </div>

                <div className="order-3 min-w-0 md:col-start-1 md:row-start-2">
                  <ul className="space-y-3 border-t border-white/10 pt-4">
                    {plan.features.map((feat) => (
                      <li
                        key={feat}
                        className="flex items-start gap-2.5 text-xs leading-relaxed sm:text-sm"
                        style={{ color: 'var(--color-on-surface-variant)' }}
                      >
                        <MaterialIcon
                          icon="check_circle"
                          className="mt-0.5 shrink-0 text-base"
                          style={{ color: 'var(--color-tertiary)' }}
                        />
                        <span>{feat}</span>
                      </li>
                    ))}
                  </ul>
                  <button
                    type="button"
                    onClick={() => setSelectedTier(plan.id)}
                    aria-pressed={isSelected}
                    className="mt-5 inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-full border px-4 py-2.5 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
                    style={{
                      backgroundColor: isSelected
                        ? 'var(--color-primary-container)'
                        : 'var(--color-surface-container-high)',
                      borderColor: isSelected
                        ? 'rgba(158, 202, 255, 0.3)'
                        : 'rgba(191, 199, 212, 0.12)',
                      color: isSelected
                        ? 'var(--color-on-primary)'
                        : 'var(--color-on-surface)',
                    }}
                  >
                    <MaterialIcon
                      icon={
                        isSelected ? 'check_circle' : 'radio_button_unchecked'
                      }
                      className="text-base"
                    />
                    {isSelected ? 'Selected' : 'Choose'} {plan.name}
                  </button>
                </div>
                {isSelected ? (
                  <section
                    aria-labelledby="checkout-heading"
                    className="order-2 mt-5 min-w-0 space-y-4 rounded-2xl border p-4 sm:p-5 md:col-start-2 md:row-span-2 md:row-start-1 md:mt-0"
                    style={{
                      backgroundColor: 'var(--color-surface-container-lowest)',
                      borderColor: 'rgba(158, 202, 255, 0.22)',
                    }}
                  >
                    <div>
                      <p
                        className="text-xs font-semibold uppercase tracking-[0.16em]"
                        style={{ color: 'var(--color-primary)' }}
                      >
                        Secure hosted payment
                      </p>
                      <h3
                        id="checkout-heading"
                        className="mt-2 text-xl font-semibold"
                        style={{ fontFamily: 'var(--font-display)' }}
                      >
                        Link your pass to your device
                      </h3>
                      <p
                        className="mt-2 text-sm leading-relaxed"
                        style={{ color: 'var(--color-on-surface-variant)' }}
                      >
                        Pay once through Payonify. Your Sync Code and one-time
                        Recovery Key are issued after payment.
                      </p>
                    </div>

                    <div>
                      <label
                        htmlFor="upgrade-device-id"
                        className="mb-2 block text-sm font-semibold"
                        style={{ color: 'var(--color-on-surface)' }}
                      >
                        Device ID
                      </label>
                      <input
                        id="upgrade-device-id"
                        type="text"
                        value={deviceId}
                        onChange={(e) => setDeviceId(e.target.value)}
                        placeholder="Paste Device ID from Captionary app"
                        autoComplete="off"
                        spellCheck={false}
                        className="min-h-12 w-full min-w-0 rounded-xl border px-4 py-3 text-sm outline-none focus-visible:ring-2 focus-visible:ring-[var(--color-primary)]"
                        style={{
                          backgroundColor: 'var(--color-surface-container-low)',
                          color: 'var(--color-on-surface)',
                          borderColor: 'rgba(137, 145, 157, 0.34)',
                          fontFamily: 'monospace',
                        }}
                      />
                      <p
                        className="mt-2 text-xs leading-relaxed"
                        style={{ color: 'var(--color-on-surface-variant)' }}
                      >
                        Copy this from Upgrade Pro in Captionary, or open this
                        page with the Upgrade button in the app.{' '}
                        <Link to="/terms" className="underline">
                          Privacy & Terms
                        </Link>
                        .
                      </p>
                    </div>

                    {error ? (
                      <div
                        role="alert"
                        className="flex items-start gap-2 rounded-xl border p-3 text-sm"
                        style={{
                          backgroundColor: 'rgba(244, 67, 54, 0.14)',
                          borderColor: 'rgba(244, 67, 54, 0.28)',
                          color: '#ff8a80',
                        }}
                      >
                        <MaterialIcon icon="error" className="shrink-0 text-lg" />
                        <span className="min-w-0 break-words">{error}</span>
                      </div>
                    ) : null}

                    <div
                      className="rounded-xl border p-4"
                      style={{
                        backgroundColor: 'var(--color-surface-container-low)',
                        borderColor: 'rgba(137, 145, 157, 0.18)',
                      }}
                    >
                      <div className="flex items-center justify-between gap-3">
                        <div className="min-w-0">
                          <p
                            className="text-xs font-semibold uppercase tracking-[0.16em]"
                            style={{ color: 'var(--color-secondary)' }}
                          >
                            Your order
                          </p>
                          <p className="mt-1 truncate text-sm font-semibold">
                            {plan.name}
                          </p>
                        </div>
                        <strong className="shrink-0 text-sm">
                          {plan.priceLabel} USD
                        </strong>
                      </div>
                      <div className="mt-3 flex flex-wrap items-center justify-between gap-x-3 gap-y-1 border-t border-white/10 pt-3 text-xs">
                        <span
                          style={{ color: 'var(--color-on-surface-variant)' }}
                        >
                          {plan.cadence}
                        </span>
                        <span>No automatic renewal</span>
                      </div>
                    </div>

                    <button
                      type="submit"
                      disabled={submitting}
                      className="flex min-h-12 w-full cursor-pointer items-center justify-center gap-2 rounded-full px-5 py-3 text-sm font-bold shadow-lg transition-transform hover:scale-[1.01] focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)] disabled:cursor-not-allowed disabled:opacity-60 motion-reduce:transform-none motion-reduce:transition-none"
                      style={{
                        backgroundImage:
                          'linear-gradient(105deg, #006db5, #650879)',
                        color: '#ffffff',
                        boxShadow: '0 10px 28px rgba(33, 150, 243, 0.2)',
                      }}
                    >
                      <MaterialIcon icon="lock" className="text-base" />
                      {submitting ? 'Starting Payonify…' : 'Pay with Payonify'}
                    </button>
                    <p
                      className="text-center text-[11px] leading-relaxed"
                      style={{ color: 'var(--color-on-surface-variant)' }}
                    >
                      Hosted checkout opens outside Captionary.{' '}
                      <Link
                        to="/donate"
                        className="font-semibold underline underline-offset-2"
                        style={{ color: 'var(--color-primary)' }}
                      >
                        Support the project
                      </Link>
                      .
                    </p>
                  </section>
                ) : null}
              </article>
            );
          })}
          </div>
        </section>
      </form>
    </div>
  );
};
