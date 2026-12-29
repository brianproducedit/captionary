import React, { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';
import { publicConfig } from '../config/public';

type UpgradeTier = 'pass24h' | 'creatorPro';
type CheckoutCurrency = 'usd' | 'zwg';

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
    cadence: 'one-time · 24 hours',
    description: 'Ideal for a single project or quick batch of videos.',
    features: [
      'Cloud AI Whisper Large v3 Turbo',
      '4K 60fps clean export',
      'Up to 150 min/day Cloud AI fair use',
    ],
  },
  {
    id: 'creatorPro',
    name: 'Creator Pro',
    priceLabel: '$7.99',
    cadence: '30 days access',
    badge: 'Most Popular',
    description: 'Built for daily creators needing fast, accurate cloud captions.',
    features: [
      'Cloud AI Whisper Large v3 Turbo',
      '4K 60fps clean export & all styles',
      'Up to 300 min/day Cloud AI fair use',
    ],
  },
];

function parseInitialTier(raw: string | null): UpgradeTier {
  return raw === 'pass24h' ? 'pass24h' : 'creatorPro';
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
  const [currency, setCurrency] = useState<CheckoutCurrency>('usd');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const isCancelled = searchParams.get('status') === 'cancelled';

  const handleCheckout = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);

    const trimmedDeviceId = deviceId.trim();
    if (trimmedDeviceId.length < 4) {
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
            currency,
          }),
        },
      );

      const data = (await response.json().catch(() => ({}))) as {
        ok?: boolean;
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

      window.location.assign(data.checkoutUrl);
    } catch {
      setError('Network error while contacting the Captionary checkout API.');
    } finally {
      setSubmitting(false);
    }
  };

  const activePlan = PLANS.find((p) => p.id === selectedTier) ?? PLANS[1];

  return (
    <div
      className="max-w-5xl mx-auto pb-[var(--spacing-space-2xl)] pt-8"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <div className="text-center max-w-2xl mx-auto mb-[var(--spacing-space-xl)]">
        <div
          className="inline-flex items-center gap-2 px-3 py-1 rounded-full text-xs font-semibold uppercase tracking-wider mb-4"
          style={{
            backgroundColor: 'rgba(63, 81, 181, 0.16)',
            color: 'var(--color-primary)',
            fontFamily: 'var(--font-body)',
          }}
        >
          <MaterialIcon icon="bolt" className="text-base" />
          Payonify Checkout · Cloud AI Pro
        </div>
        <h1
          className="tracking-tight mb-3"
          style={{
            fontFamily: 'var(--font-display)',
            fontSize: 'var(--text-headline-xl)',
            color: 'var(--color-on-surface)',
          }}
        >
          Upgrade to Captionary Pro
        </h1>
        <p
          style={{
            fontFamily: 'var(--font-body)',
            fontSize: 'var(--text-body-lg)',
            color: 'var(--color-on-surface-variant)',
          }}
        >
          Unlock fast Cloud AI transcription with Whisper Large v3 Turbo. Pay
          via EcoCash, InnBucks, or card through Payonify and get an instant
          Sync Code for your device.
        </p>
      </div>

      {isCancelled ? (
        <div
          className="mb-6 rounded-DEFAULT p-4 flex items-center gap-3"
          style={{
            backgroundColor: 'rgba(255, 193, 7, 0.12)',
            border: '1px solid rgba(255, 193, 7, 0.3)',
            color: 'var(--color-attention-yellow)',
          }}
        >
          <MaterialIcon icon="info" className="text-xl shrink-0" />
          <span className="text-sm">
            Checkout was cancelled. You can choose a plan below and try again
            whenever you are ready.
          </span>
        </div>
      ) : null}

      <form onSubmit={handleCheckout} className="space-y-8">
        <div className="grid grid-cols-1 md:grid-cols-2 gap-6">
          {PLANS.map((plan) => {
            const isSelected = selectedTier === plan.id;
            return (
              <button
                key={plan.id}
                type="button"
                onClick={() => setSelectedTier(plan.id)}
                aria-pressed={isSelected}
                className="text-left rounded-lg p-6 transition-all cursor-pointer"
                style={{
                  backgroundColor: isSelected ? '#1c1f2e' : '#141414',
                  border: isSelected
                    ? '2px solid var(--color-primary)'
                    : '1px solid var(--color-outline-variant)',
                }}
              >
                <div className="flex items-start justify-between gap-3 mb-3">
                  <div>
                    <h2
                      style={{
                        fontFamily: 'var(--font-display)',
                        fontSize: 'var(--text-headline-sm)',
                        color: 'var(--color-on-surface)',
                      }}
                    >
                      {plan.name}
                    </h2>
                    <p
                      className="text-xs mt-0.5"
                      style={{ color: 'var(--color-on-surface-variant)' }}
                    >
                      {plan.cadence}
                    </p>
                  </div>
                  {plan.badge ? (
                    <span
                      className="px-2.5 py-0.5 rounded-full text-xs font-semibold"
                      style={{
                        backgroundColor: 'rgba(63, 81, 181, 0.2)',
                        color: 'var(--color-primary)',
                      }}
                    >
                      {plan.badge}
                    </span>
                  ) : null}
                </div>

                <div className="flex items-baseline gap-1 mb-3">
                  <span
                    className="text-3xl font-bold"
                    style={{
                      fontFamily: 'var(--font-display)',
                      color: 'var(--color-on-surface)',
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
                  className="text-sm mb-4"
                  style={{ color: 'var(--color-on-surface-variant)' }}
                >
                  {plan.description}
                </p>

                <ul className="space-y-2">
                  {plan.features.map((feat) => (
                    <li
                      key={feat}
                      className="flex items-center gap-2 text-sm"
                      style={{ color: 'var(--color-on-surface)' }}
                    >
                      <MaterialIcon
                        icon="check_circle"
                        className="text-base shrink-0"
                        style={{ color: 'var(--color-tertiary)' }}
                      />
                      <span>{feat}</span>
                    </li>
                  ))}
                </ul>
              </button>
            );
          })}
        </div>

        <div
          className="rounded-lg p-6 space-y-5"
          style={{
            backgroundColor: '#141414',
            border: '1px solid var(--color-outline-variant)',
          }}
        >
          <div className="grid grid-cols-1 md:grid-cols-12 gap-5">
            <div className="md:col-span-8">
              <label
                htmlFor="upgrade-device-id"
                className="block text-sm font-medium mb-2"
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
                className="w-full px-4 py-3 rounded-DEFAULT text-sm outline-none"
                style={{
                  backgroundColor: '#1c1b1b',
                  color: 'var(--color-on-surface)',
                  border: '1px solid var(--color-outline-variant)',
                  fontFamily: 'monospace',
                }}
              />
              <p
                className="text-xs mt-1.5"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                Open Captionary → Upgrade Pro to copy your Device ID, or tap
                &ldquo;Upgrade via Web&rdquo; inside the app to pre-fill this
                automatically.
              </p>
            </div>

            <div className="md:col-span-4">
              <span
                className="block text-sm font-medium mb-2"
                style={{ color: 'var(--color-on-surface)' }}
              >
                Currency
              </span>
              <div className="grid grid-cols-2 gap-2">
                {(['usd', 'zwg'] as const).map((code) => {
                  const active = currency === code;
                  return (
                    <button
                      key={code}
                      type="button"
                      onClick={() => setCurrency(code)}
                      className="py-3 rounded-DEFAULT text-sm font-semibold uppercase cursor-pointer"
                      style={{
                        backgroundColor: active
                          ? 'var(--color-primary-container)'
                          : '#1c1b1b',
                        color: active
                          ? 'var(--color-on-primary-container)'
                          : 'var(--color-on-surface-variant)',
                        border: '1px solid var(--color-outline-variant)',
                      }}
                    >
                      {code}
                    </button>
                  );
                })}
              </div>
            </div>
          </div>

          {error ? (
            <div
              role="alert"
              className="rounded-DEFAULT p-3 text-sm flex items-center gap-2"
              style={{
                backgroundColor: 'rgba(244, 67, 54, 0.14)',
                color: '#ff8a80',
              }}
            >
              <MaterialIcon icon="error" className="text-lg shrink-0" />
              <span>{error}</span>
            </div>
          ) : null}

          <div className="flex flex-col sm:flex-row items-center justify-between gap-4 pt-2">
            <div
              className="text-xs"
              style={{ color: 'var(--color-on-surface-variant)' }}
            >
              Selected: <strong>{activePlan.name}</strong> ({activePlan.priceLabel}{' '}
              {currency.toUpperCase()})
            </div>
            <div className="flex items-center gap-3 w-full sm:w-auto">
              <Link
                to="/donate"
                className="px-4 py-3 rounded-full text-sm"
                style={{
                  backgroundColor: 'var(--color-surface-container-high)',
                  color: 'var(--color-on-surface)',
                }}
              >
                Looking to donate?
              </Link>
              <button
                type="submit"
                disabled={submitting}
                className="flex-1 sm:flex-initial px-6 py-3 rounded-full font-semibold text-sm cursor-pointer disabled:opacity-60 flex items-center justify-center gap-2"
                style={{
                  backgroundImage:
                    'linear-gradient(to right, var(--color-primary-container), #673AB7)',
                  color: 'var(--color-on-primary)',
                }}
              >
                <MaterialIcon icon="lock" className="text-base" />
                {submitting ? 'Starting Payonify...' : 'Pay with Payonify'}
              </button>
            </div>
          </div>
        </div>
      </form>
    </div>
  );
};
