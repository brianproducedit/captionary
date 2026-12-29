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
      '1080p / 4K clean export',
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
      '45 min/day burst cap · 4K clean export',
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
      '60 min/day burst cap · 4K clean export',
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

      if (data.orderRef && data.claimToken) {
        try {
          window.sessionStorage.setItem(
            `captionary_claim_${data.orderRef}`,
            data.claimToken,
          );
        } catch {
          // Ignore storage quota errors
        }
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
      className="max-w-6xl mx-auto pb-[var(--spacing-space-2xl)] pt-8"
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
          Payonify Checkout · Manual Renewal Only
        </div>
        <h1
          className="tracking-tight mb-3"
          style={{
            fontFamily: 'var(--font-display)',
            fontSize: 'var(--text-headline-xl)',
            color: 'var(--color-on-surface)',
          }}
        >
          Upgrade to Cloud Pro
        </h1>
        <p
          style={{
            fontFamily: 'var(--font-body)',
            fontSize: 'var(--text-body-lg)',
            color: 'var(--color-on-surface-variant)',
          }}
        >
          Pay once via EcoCash, InnBucks, or card. No auto-renewal and no
          account required — you receive a Sync Code and a one-time Recovery Key.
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
            Checkout was cancelled. Choose a plan below whenever you are ready.
          </span>
        </div>
      ) : null}

      <form onSubmit={handleCheckout} className="space-y-8">
        <div className="grid grid-cols-1 md:grid-cols-3 gap-5">
          {PLANS.map((plan) => {
            const isSelected = selectedTier === plan.id;
            return (
              <button
                key={plan.id}
                type="button"
                onClick={() => setSelectedTier(plan.id)}
                aria-pressed={isSelected}
                className="text-left rounded-lg p-6 transition-all cursor-pointer flex flex-col justify-between"
                style={{
                  backgroundColor: isSelected ? '#1c1f2e' : '#141414',
                  border: isSelected
                    ? '2px solid var(--color-primary)'
                    : '1px solid var(--color-outline-variant)',
                }}
              >
                <div>
                  <div className="flex items-start justify-between gap-2 mb-3">
                    <div>
                      <h2
                        style={{
                          fontFamily: 'var(--font-display)',
                          fontSize: 'var(--text-title-lg)',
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
                        className="px-2.5 py-0.5 rounded-full text-xs font-semibold shrink-0"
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
                </div>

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
          <div>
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
              Open Captionary → Upgrade Pro to copy your Device ID, or tap an
              Upgrade button inside the app to pre-fill it automatically.{' '}
              <Link to="/terms" className="underline">
                Privacy & Terms
              </Link>
              .
            </p>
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
              Selected: <strong>{activePlan.name}</strong> (
              {activePlan.priceLabel} USD)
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
