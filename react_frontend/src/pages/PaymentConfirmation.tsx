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
  const storageKey = `captionary_claim_${orderRef}`;
  try {
    const fromLocalStorage = window.localStorage.getItem(storageKey);
    if (fromLocalStorage) return fromLocalStorage;
  } catch {
    // Continue to session storage for older checkouts and restricted browsers.
  }
  try {
    return window.sessionStorage.getItem(storageKey) ?? '';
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
      setPollState((prev) => ({
        ...prev,
        loading: true,
        error: undefined,
      }));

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

        if (data.status === 'paid' && data.syncCode) {
          const storageKey = `captionary_claim_${ref}`;
          try {
            window.localStorage.removeItem(storageKey);
          } catch {
            // The code has been claimed; storage cleanup is best effort.
          }
          try {
            window.sessionStorage.removeItem(storageKey);
          } catch {
            // The code has been claimed; storage cleanup is best effort.
          }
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
    const paymentReceived = pollState.status === 'paid';
    const isPaid = paymentReceived && Boolean(pollState.syncCode);
    const claimUnavailable = paymentReceived && !pollState.syncCode;
    const isFailed = pollState.status === 'failed' || pollState.status === 'cancelled';

    return (
      <div
        className="max-w-5xl mx-auto pb-[var(--spacing-space-3xl)] pt-6 sm:pt-10"
        style={{
          paddingLeft: 'var(--spacing-margin-mobile)',
          paddingRight: 'var(--spacing-margin-mobile)',
        }}
      >
        <div
          className="relative overflow-hidden rounded-[1.75rem] border p-5 shadow-2xl sm:p-8 lg:p-10"
          style={{
            backgroundColor: 'var(--color-surface-container-lowest)',
            backgroundImage:
              'radial-gradient(circle at 50% 0%, rgba(33, 150, 243, 0.1), transparent 38%), radial-gradient(circle at 95% 35%, rgba(134, 3, 156, 0.1), transparent 30%)',
            borderColor: 'rgba(137, 145, 157, 0.24)',
          }}
        >
          <div className="flex flex-col items-center text-center space-y-4">
            <div
              className="w-20 h-20 rounded-full flex items-center justify-center"
              style={{
                backgroundColor: '#1c1b1b',
                color: paymentReceived
                  ? 'var(--color-tertiary)'
                  : isFailed
                    ? '#ff8a80'
                    : 'var(--color-attention-yellow)',
              }}
            >
              <MaterialIcon
                icon={paymentReceived ? 'verified' : isFailed ? 'cancel' : 'schedule'}
                className="text-[44px]"
              />
            </div>

            <div
              role="status"
              aria-live="polite"
              className="inline-flex items-center gap-2 px-4 py-1 rounded-full uppercase text-xs font-semibold"
              style={{
                backgroundColor: paymentReceived
                  ? 'rgba(66, 165, 71, 0.16)'
                  : isFailed
                    ? 'rgba(244, 67, 54, 0.16)'
                    : 'rgba(255, 193, 7, 0.15)',
                color: paymentReceived
                  ? 'var(--color-tertiary)'
                  : isFailed
                    ? '#ff8a80'
                    : 'var(--color-attention-yellow)',
              }}
            >
              {isPaid
                ? 'Verified via Payonify'
                : claimUnavailable
                  ? 'Payment received'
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
                : claimUnavailable
                  ? 'Payment confirmed'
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
                : claimUnavailable
                  ? 'Payonify confirmed this payment, but this browser session cannot access the private activation claim token. Return to the same browser tab and site where you started checkout to reveal your codes. Do not pay again.'
                : isFailed
                  ? 'No charge was settled for this order. You can start a new checkout anytime.'
                  : pollState.error ||
                    'Waiting for Payonify webhook confirmation. This usually takes a few seconds.'}
            </p>
          </div>

          <ol
            aria-label="Payment and activation progress"
            className="mt-8 grid grid-cols-1 gap-2 sm:grid-cols-3"
          >
            {[
              {
                title: 'Checkout started',
                detail: 'Order created',
                icon: 'receipt_long',
                color: 'var(--color-primary)',
              },
              {
                title: paymentReceived
                  ? 'Payment received'
                  : isFailed
                    ? 'Payment not completed'
                    : 'Checking payment',
                detail: paymentReceived
                  ? 'Provider confirmed'
                  : isFailed
                    ? 'No charge settled'
                    : 'Waiting for provider',
                icon: paymentReceived ? 'check_circle' : isFailed ? 'cancel' : 'schedule',
                color: paymentReceived
                  ? 'var(--color-tertiary)'
                  : isFailed
                    ? '#ff8a80'
                    : 'var(--color-attention-yellow)',
              },
              {
                title: 'Activate your pass',
                detail: isPaid
                  ? 'Use your Sync Code'
                  : claimUnavailable
                    ? 'Return to checkout session'
                    : 'Code after confirmation',
                icon: 'smartphone',
                color: 'var(--color-secondary)',
              },
            ].map((step, index) => (
              <li
                key={step.title}
                className="flex items-start gap-3 rounded-xl border p-3"
                style={{
                  backgroundColor: 'var(--color-surface-container-low)',
                  borderColor: 'rgba(137, 145, 157, 0.16)',
                }}
              >
                <MaterialIcon
                  icon={step.icon}
                  className="mt-0.5 text-lg"
                  style={{ color: step.color }}
                />
                <span>
                  <span
                    className="block text-xs font-semibold"
                    style={{ color: 'var(--color-on-surface)' }}
                  >
                    {String(index + 1).padStart(2, '0')} · {step.title}
                  </span>
                  <span
                    className="mt-1 block text-[10px]"
                    style={{ color: 'var(--color-on-surface-variant)' }}
                  >
                    {step.detail}
                  </span>
                </span>
              </li>
            ))}
          </ol>

          {isPaid && pollState.syncCode ? (
            <div
              className="mt-6 rounded-2xl border p-5 text-center sm:p-7"
              style={{
                backgroundColor: 'rgba(120, 220, 119, 0.06)',
                borderColor: 'rgba(120, 220, 119, 0.3)',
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
                    backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
                    color: '#ffffff',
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
              {!isFailed && !claimUnavailable ? (
                <button
                  type="button"
                  onClick={() => void fetchOrderStatus(orderRef)}
                  disabled={pollState.loading}
                  className="px-6 py-3 rounded-full font-semibold text-sm cursor-pointer"
                  style={{
                    backgroundColor: 'var(--color-surface-container-high)',
                    color: 'var(--color-on-surface)',
                    opacity: pollState.loading ? 0.6 : 1,
                    cursor: pollState.loading ? 'wait' : 'pointer',
                  }}
                >
                  {pollState.loading ? 'Checking...' : 'Refresh status'}
                </button>
              ) : null}
              <Link
                to={claimUnavailable ? '/' : '/upgrade'}
                className="rounded-full px-6 py-3 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
                style={{
                  backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
                  color: '#ffffff',
                }}
              >
                {isFailed
                  ? 'Try upgrade again'
                  : claimUnavailable
                    ? 'Back to Captionary'
                    : 'Back to upgrade'}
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
      className="max-w-7xl mx-auto flex flex-col pb-[var(--spacing-space-3xl)]"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <div className="relative mx-auto w-full max-w-6xl pt-6 pb-[var(--spacing-space-xl)] sm:pt-10">
        <div
          className="relative overflow-hidden rounded-[1.75rem] border p-5 shadow-2xl sm:p-8 lg:p-10"
          style={{
            backgroundColor: 'var(--color-surface-container-lowest)',
            backgroundImage:
              'radial-gradient(circle at 90% 5%, rgba(255, 193, 7, 0.11), transparent 32%), linear-gradient(115deg, rgba(33, 150, 243, 0.06), transparent 60%)',
            borderColor: 'rgba(137, 145, 157, 0.24)',
          }}
        >
          <div className="flex flex-col items-center text-center space-y-[var(--spacing-space-md)]">
            <div
              className="relative w-20 h-20 rounded-full flex items-center justify-center"
              style={{ backgroundColor: 'rgba(255, 193, 7, 0.1)', color: 'var(--color-attention-yellow)' }}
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
              className="md:col-span-7 rounded-2xl border p-[var(--spacing-space-lg)]"
              style={{
                backgroundColor: 'var(--color-surface-container-low)',
                borderColor: 'rgba(137, 145, 157, 0.16)',
              }}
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
                    ${amount.toFixed(2)} USD · {tierName}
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
              className="md:col-span-5 rounded-2xl border p-[var(--spacing-space-lg)]"
              style={{
                backgroundColor: 'var(--color-surface-container-low)',
                borderColor: 'rgba(137, 145, 157, 0.16)',
              }}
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
                backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
                color: '#ffffff',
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
