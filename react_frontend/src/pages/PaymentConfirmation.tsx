import React, { useCallback, useEffect, useState } from 'react';
import { useLocation, useSearchParams, Link } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';
import captionaryLogo from '../assets/images/captionary_logo.png';
import { publicConfig } from '../config/public';
import { copyText } from '../lib/donate';
import type { PaymentLocationState } from '../types/donation';

interface CheckoutStatusResponse {
  ok?: boolean;
  orderRef?: string;
  status?: 'pending' | 'paid' | 'failed' | 'cancelled';
  tier?: 'pass24h' | 'pass30d' | 'pass365d' | 'creatorPro';
  syncCode?: string | null;
  recoveryKey?: string | null;
  error?: string;
}

const POLL_INTERVAL_MS = 2500;
const MAX_POLL_ATTEMPTS = 12;

function tierDisplayName(tier?: string): string {
  if (tier === 'pass24h') return '24-Hour Pass';
  if (tier === 'pass30d') return '30-Day Creator Pass';
  if (tier === 'pass365d') return '365-Day Cloud Pro';
  if (tier === 'creatorPro') return 'Creator Pro';
  return 'Captionary Pro';
}

function readClaimToken(orderRef: string, searchParams: URLSearchParams): string {
  const fromUrl = searchParams.get('claim')?.trim();
  if (fromUrl) return fromUrl;
  if (!orderRef) return '';
  try {
    return window.sessionStorage.getItem(`captionary_claim_${orderRef}`) ?? '';
  } catch {
    return '';
  }
}

export const PaymentConfirmation: React.FC = () => {
  const location = useLocation();
  const [searchParams] = useSearchParams();
  const orderRef = searchParams.get('ref')?.trim() ?? '';
  const state = (location.state as PaymentLocationState) || {};

  const amount = state.amount ?? 10;
  const tierName = state.tierName ?? 'Supporter';
  const paymentMethodTitle = state.paymentMethodTitle ?? 'External checkout';
  const message = state.message;
  const instructions = state.instructions;

  const [copied, setCopied] = useState(false);
  const [copiedRecovery, setCopiedRecovery] = useState(false);
  const [pollState, setPollState] = useState<{
    loading: boolean;
    status: 'pending' | 'paid' | 'failed' | 'cancelled' | 'error';
    tier?: string;
    syncCode?: string | null;
    recoveryKey?: string | null;
    error?: string;
  }>({
    loading: Boolean(orderRef),
    status: 'pending',
  });

  const claimToken = readClaimToken(orderRef, searchParams);

  const fetchOrderStatus = useCallback(
    async (ref: string) => {
      try {
        const claimParam = claimToken
          ? `&claim=${encodeURIComponent(claimToken)}`
          : '';
        const response = await fetch(
          `${publicConfig.apiBaseUrl}/api/checkout/status?ref=${encodeURIComponent(ref)}${claimParam}`,
        );
        const data = (await response.json().catch(() => ({}))) as CheckoutStatusResponse;
        if (!response.ok || !data.ok || !data.status) {
          setPollState({
            loading: false,
            status: 'error',
            error: data.error || `Could not check order status (HTTP ${response.status}).`,
          });
          return 'error' as const;
        }

        setPollState((prev) => ({
          loading: false,
          status: data.status!,
          tier: data.tier,
          syncCode: data.syncCode ?? prev.syncCode ?? null,
          recoveryKey: data.recoveryKey ?? prev.recoveryKey ?? null,
        }));
        return data.status;
      } catch {
        setPollState({
          loading: false,
          status: 'error',
          error: 'Network error while verifying Payonify order status.',
        });
        return 'error' as const;
      }
    },
    [claimToken, setPollState],
  );

  useEffect(() => {
    if (!orderRef) return;

    let cancelled = false;
    let attempts = 0;
    let timerId: number | undefined;

    const run = async () => {
      const status = await fetchOrderStatus(orderRef);
      attempts += 1;
      if (!cancelled && status === 'pending' && attempts < MAX_POLL_ATTEMPTS) {
        timerId = window.setTimeout(run, POLL_INTERVAL_MS);
      }
    };

    void run();

    return () => {
      cancelled = true;
      if (timerId !== undefined) {
        window.clearTimeout(timerId);
      }
    };
  }, [orderRef, fetchOrderStatus]);

  const handleCopy = async () => {
    const text =
      pollState.syncCode ||
      instructions ||
      `Captionary donation: $${amount} USD via ${paymentMethodTitle}`;
    const ok = await copyText(text);
    if (ok) {
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2000);
    }
  };

  if (orderRef) {
    const isPaid = pollState.status === 'paid' && Boolean(pollState.syncCode);
    const isFailed = pollState.status === 'failed' || pollState.status === 'cancelled';

    return (
      <div
        className="max-w-4xl mx-auto pb-[var(--spacing-space-xl)] pt-8"
        style={{
          paddingLeft: 'var(--spacing-margin-mobile)',
          paddingRight: 'var(--spacing-margin-mobile)',
        }}
      >
        <div
          className="rounded-lg shadow-2xl overflow-hidden p-[var(--spacing-space-md)] md:p-[var(--spacing-space-2xl)]"
          style={{ backgroundColor: '#141414' }}
        >
          <div className="flex flex-col items-center text-center space-y-4">
            <div
              className="w-20 h-20 rounded-full flex items-center justify-center"
              style={{
                backgroundColor: '#1c1b1b',
                color: isPaid
                  ? 'var(--color-tertiary)'
                  : isFailed
                    ? '#ff8a80'
                    : 'var(--color-attention-yellow)',
              }}
            >
              <MaterialIcon
                icon={isPaid ? 'verified' : isFailed ? 'cancel' : 'schedule'}
                className="text-[44px]"
              />
            </div>

            <div
              className="inline-flex items-center gap-2 px-4 py-1 rounded-full uppercase text-xs font-semibold"
              style={{
                backgroundColor: isPaid
                  ? 'rgba(66, 165, 71, 0.16)'
                  : isFailed
                    ? 'rgba(244, 67, 54, 0.16)'
                    : 'rgba(255, 193, 7, 0.15)',
                color: isPaid
                  ? 'var(--color-tertiary)'
                  : isFailed
                    ? '#ff8a80'
                    : 'var(--color-attention-yellow)',
              }}
            >
              {isPaid
                ? 'Verified via Payonify'
                : isFailed
                  ? `Payment ${pollState.status}`
                  : 'Checking payment status'}
            </div>

            <h1
              style={{
                fontFamily: 'var(--font-display)',
                fontSize: 'var(--text-headline-xl)',
                color: 'var(--color-on-surface)',
              }}
            >
              {isPaid
                ? `${tierDisplayName(pollState.tier)} Unlocked`
                : isFailed
                  ? 'Checkout was not completed'
                  : 'Confirming your Payonify payment'}
            </h1>

            <p
              className="max-w-xl"
              style={{
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-body-lg)',
                color: 'var(--color-on-surface-variant)',
              }}
            >
              {isPaid
                ? 'Copy your Sync Code below or tap Open in Captionary App to activate Cloud AI Pro on your device.'
                : isFailed
                  ? 'No charge was settled for this order. You can start a new checkout anytime.'
                  : pollState.error ||
                    'Waiting for Payonify webhook confirmation. This usually takes a few seconds.'}
            </p>
          </div>

          {isPaid && pollState.syncCode ? (
            <div
              className="mt-8 rounded-DEFAULT p-6 text-center space-y-4"
              style={{
                backgroundColor: '#1c1b1b',
                border: '1px solid rgba(66, 165, 71, 0.35)',
              }}
            >
              <div
                className="text-xs uppercase tracking-wider"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                Your Sync Code · Order {orderRef}
              </div>
              <div
                data-testid="sync-code-value"
                className="text-2xl md:text-3xl font-bold tracking-widest select-all"
                style={{
                  fontFamily: 'monospace',
                  color: 'var(--color-on-surface)',
                }}
              >
                {pollState.syncCode}
              </div>
              <div className="flex flex-col sm:flex-row items-center justify-center gap-3 pt-2">
                <button
                  type="button"
                  onClick={handleCopy}
                  className="w-full sm:w-auto px-5 py-2.5 rounded-full font-semibold text-sm cursor-pointer"
                  style={{
                    backgroundColor: 'var(--color-surface-container-high)',
                    color: 'var(--color-on-surface)',
                  }}
                >
                  {copied ? 'Copied Sync Code' : 'Copy Sync Code'}
                </button>
                <a
                  href={`captionary://activate?code=${encodeURIComponent(pollState.syncCode)}`}
                  className="w-full sm:w-auto px-6 py-2.5 rounded-full font-semibold text-sm flex items-center justify-center gap-2"
                  style={{
                    backgroundImage:
                      'linear-gradient(to right, var(--color-primary-container), #673AB7)',
                    color: 'var(--color-on-primary)',
                  }}
                >
                  <MaterialIcon icon="open_in_new" className="text-base" />
                  Open in Captionary App
                </a>
              </div>

              {pollState.recoveryKey ? (
                <div
                  className="mt-6 pt-5 border-t border-white/10 text-left space-y-2"
                >
                  <div
                    className="text-xs font-semibold uppercase tracking-wider"
                    style={{ color: 'var(--color-attention-yellow)' }}
                  >
                    Save Your One-Time Recovery Key
                  </div>
                  <p
                    className="text-xs"
                    style={{ color: 'var(--color-on-surface-variant)' }}
                  >
                    Store this key somewhere safe outside your phone. If you
                    lose your phone, this is the only way to transfer your
                    accountless pass.
                  </p>
                  <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-2 pt-1">
                    <code
                      data-testid="recovery-key-value"
                      className="text-sm font-bold select-all"
                      style={{ color: 'var(--color-on-surface)' }}
                    >
                      {pollState.recoveryKey}
                    </code>
                    <button
                      type="button"
                      onClick={async () => {
                        const ok = await copyText(pollState.recoveryKey!);
                        if (ok) {
                          setCopiedRecovery(true);
                          window.setTimeout(() => setCopiedRecovery(false), 2000);
                        }
                      }}
                      className="px-4 py-1.5 rounded-full text-xs font-semibold cursor-pointer self-start sm:self-auto"
                      style={{
                        backgroundColor: 'var(--color-surface-container-high)',
                        color: 'var(--color-on-surface)',
                      }}
                    >
                      {copiedRecovery ? 'Copied Recovery Key' : 'Copy Recovery Key'}
                    </button>
                  </div>
                </div>
              ) : null}
            </div>
          ) : (
            <div className="mt-8 flex flex-col sm:flex-row items-center justify-center gap-3">
              {!isFailed ? (
                <button
                  type="button"
                  onClick={() => void fetchOrderStatus(orderRef)}
                  className="px-6 py-3 rounded-full font-semibold text-sm cursor-pointer"
                  style={{
                    backgroundColor: 'var(--color-surface-container-high)',
                    color: 'var(--color-on-surface)',
                  }}
                >
                  {pollState.loading ? 'Checking...' : 'Refresh status'}
                </button>
              ) : null}
              <Link
                to="/upgrade"
                className="px-6 py-3 rounded-full font-semibold text-sm"
                style={{
                  backgroundImage:
                    'linear-gradient(to right, var(--color-primary-container), #673AB7)',
                  color: 'var(--color-on-primary)',
                }}
              >
                {isFailed ? 'Try upgrade again' : 'Back to upgrade'}
              </Link>
            </div>
          )}

          <div className="mt-10 flex flex-col items-center gap-2">
            <img
              alt="Captionary Logo"
              className="w-7 h-7 rounded-full object-cover"
              src={captionaryLogo}
            />
            <span
              style={{
                fontFamily: 'var(--font-display)',
                color: 'var(--color-on-surface)',
              }}
            >
              Captionary
            </span>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div
      className="max-w-7xl mx-auto pb-[var(--spacing-space-xl)] flex flex-col"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <div className="relative max-w-4xl mx-auto w-full pt-8 pb-[var(--spacing-space-xl)]">
        <div
          className="relative rounded-lg shadow-2xl overflow-hidden p-[var(--spacing-space-md)] md:p-[var(--spacing-space-2xl)]"
          style={{ backgroundColor: '#141414' }}
        >
          <div className="flex flex-col items-center text-center space-y-[var(--spacing-space-md)]">
            <div
              className="relative w-20 h-20 rounded-full flex items-center justify-center"
              style={{ backgroundColor: '#1c1b1b', color: 'var(--color-attention-yellow)' }}
            >
              <MaterialIcon icon="schedule" className="text-[44px]" />
            </div>
            <div
              className="inline-flex items-center gap-[var(--spacing-space-xs)] px-[var(--spacing-space-md)] py-[var(--spacing-space-xxs)] rounded-full tracking-wide uppercase"
              style={{
                backgroundColor: 'rgba(255, 193, 7, 0.15)',
                color: 'var(--color-attention-yellow)',
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-caption-code)',
              }}
            >
              Pending external payment
            </div>
            <h1
              className="tracking-tight"
              style={{
                fontFamily: 'var(--font-display)',
                fontSize: 'var(--text-headline-xl)',
                color: 'var(--color-on-surface)',
              }}
            >
              You left to pay externally
            </h1>
            <p
              className="leading-relaxed max-w-2xl"
              style={{
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-body-lg)',
                color: 'var(--color-on-surface-variant)',
              }}
            >
              This static site cannot confirm, verify or settle a donation. If you completed checkout in another tab,
              thank you — we will not show a fabricated receipt here.
            </p>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-12 gap-[var(--spacing-space-lg)] mt-[var(--spacing-space-2xl)]">
            <div
              className="md:col-span-7 rounded-DEFAULT p-[var(--spacing-space-lg)]"
              style={{ backgroundColor: '#1c1b1b' }}
            >
              <div className="flex items-center justify-between mb-[var(--spacing-space-md)]">
                <span
                  style={{
                    fontFamily: 'var(--font-display)',
                    fontSize: 'var(--text-headline-sm)',
                    color: 'var(--color-on-surface)',
                  }}
                >
                  What you selected
                </span>
                <span
                  className="px-[var(--spacing-space-xs)] py-[var(--spacing-space-xxs)] rounded-full"
                  style={{
                    backgroundColor: 'var(--color-surface-container-highest)',
                    color: 'var(--color-attention-yellow)',
                    fontFamily: 'var(--font-body)',
                    fontSize: 'var(--text-caption-code)',
                  }}
                >
                  Not settled here
                </span>
              </div>
              <div className="space-y-[var(--spacing-space-md)]" style={{ fontFamily: 'var(--font-body)' }}>
                <div className="flex items-center justify-between">
                  <span style={{ color: 'var(--color-on-surface-variant)' }}>Intended amount</span>
                  <span className="font-semibold" style={{ color: 'var(--color-on-surface)' }}>
                    ${amount.toFixed(2)} · {tierName}
                  </span>
                </div>
                <div className="flex items-center justify-between">
                  <span style={{ color: 'var(--color-on-surface-variant)' }}>Method</span>
                  <span style={{ color: 'var(--color-on-surface)' }}>{paymentMethodTitle}</span>
                </div>
                {message ? (
                  <p className="italic text-sm" style={{ color: 'var(--color-on-surface-variant)' }}>
                    Note: {message}
                  </p>
                ) : null}
                <button
                  type="button"
                  onClick={handleCopy}
                  className="px-4 py-2 rounded-full cursor-pointer"
                  style={{
                    backgroundColor: 'var(--color-surface-container-high)',
                    color: 'var(--color-on-surface)',
                    fontFamily: 'var(--font-body)',
                    fontSize: 'var(--text-label-md)',
                  }}
                >
                  {copied ? 'Copied' : 'Copy instructions again'}
                </button>
              </div>
            </div>

            <div
              className="md:col-span-5 rounded-DEFAULT p-[var(--spacing-space-lg)]"
              style={{ backgroundColor: '#1c1b1b' }}
            >
              <span
                className="font-semibold uppercase"
                style={{
                  fontFamily: 'var(--font-body)',
                  fontSize: 'var(--text-label-lg)',
                  color: 'var(--color-on-surface)',
                }}
              >
                Planning estimate only
              </span>
              <p
                className="mt-[var(--spacing-space-sm)] leading-relaxed"
                style={{
                  fontFamily: 'var(--font-body)',
                  fontSize: 'var(--text-body-sm)',
                  color: 'var(--color-on-surface-variant)',
                }}
              >
                We do not claim that ${amount} helped a measured number of creators. Any impact depends on how funds
                are actually used after an external checkout.
              </p>
            </div>
          </div>

          <div className="mt-[var(--spacing-space-xl)] flex flex-col md:flex-row items-center justify-center gap-[var(--spacing-space-md)]">
            <Link
              to="/donate"
              className="w-full md:w-auto px-[var(--spacing-space-xl)] py-[var(--spacing-space-sm)] rounded-full font-semibold flex items-center justify-center gap-[var(--spacing-space-xs)]"
              style={{
                backgroundImage: 'linear-gradient(to right, var(--color-primary-container), #673AB7)',
                color: 'var(--color-on-primary)',
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-label-lg)',
              }}
            >
              Back to donate
            </Link>
            <button
              type="button"
              className="w-full md:w-auto px-[var(--spacing-space-lg)] py-[var(--spacing-space-sm)] rounded-full cursor-pointer"
              style={{
                backgroundColor: 'var(--color-surface-container-high)',
                color: 'var(--color-on-surface)',
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-label-lg)',
              }}
              onClick={() => window.print()}
            >
              Print this page
            </button>
          </div>

          <div className="mt-[var(--spacing-space-2xl)] flex flex-col items-center gap-[var(--spacing-space-xs)]">
            <img alt="Captionary Logo" className="w-7 h-7 rounded-full object-cover" src={captionaryLogo} />
            <span style={{ fontFamily: 'var(--font-display)', color: 'var(--color-on-surface)' }}>Captionary</span>
          </div>
        </div>
      </div>
    </div>
  );
};
