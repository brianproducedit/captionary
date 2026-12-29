import React, { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';
import { DonationAmountSelector } from '../components/DonationAmountSelector';
import { PaymentMethodSelector } from '../components/PaymentMethodSelector';
import { PRESET_TIERS, PAYMENT_METHODS } from '../types/donation';
import type { PaymentMethodId } from '../types/donation';
import { publicConfig } from '../config/public';
import {
  checkoutUrlFor,
  copyText,
  donationInstructions,
  isMethodEnabled,
} from '../lib/donate';

export const DonatePage: React.FC = () => {
  const navigate = useNavigate();

  const [selectedTier, setSelectedTier] = useState<string>('language');
  const [selectedAmount, setSelectedAmount] = useState<number>(10);
  const [customAmount, setCustomAmount] = useState<number>(25);
  const [giftMessage, setGiftMessage] = useState<string>('');
  const [selectedMethod, setSelectedMethod] = useState<PaymentMethodId>('kofi');
  const [online, setOnline] = useState(
    () => (typeof navigator === 'undefined' ? true : navigator.onLine),
  );
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    const goOnline = () => setOnline(true);
    const goOffline = () => setOnline(false);
    window.addEventListener('online', goOnline);
    window.addEventListener('offline', goOffline);
    return () => {
      window.removeEventListener('online', goOnline);
      window.removeEventListener('offline', goOffline);
    };
  }, []);

  const handleSelectTier = (tierId: string, amount: number) => {
    setSelectedTier(tierId);
    setSelectedAmount(amount);
  };

  const handleCustomAmountChange = (amount: number) => {
    setCustomAmount(amount);
    if (selectedTier === 'custom') {
      setSelectedAmount(amount);
    }
  };

  const getTierDisplayName = (): string => {
    if (selectedTier === 'custom') return 'Custom Fuel Contribution';
    const found = PRESET_TIERS.find((t) => t.id === selectedTier);
    return found ? found.name : 'Language Champion';
  };

  const getMethodDisplayName = (): string => {
    const found = PAYMENT_METHODS.find((m) => m.id === selectedMethod);
    return found ? found.name : 'Ko-fi';
  };

  const methodEnabled = isMethodEnabled(selectedMethod);
  const checkoutUrl = checkoutUrlFor(selectedMethod);
  const canContinue =
    online && methodEnabled && (Boolean(checkoutUrl) || selectedMethod === 'crypto');

  const handleCopyInstructions = async () => {
    const ok = await copyText(donationInstructions(selectedAmount, selectedMethod));
    if (ok) {
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2400);
    }
  };

  const goPending = () => {
    navigate('/payment-confirmation', {
      state: {
        amount: selectedAmount,
        tierName: getTierDisplayName(),
        paymentMethod: selectedMethod,
        paymentMethodTitle: getMethodDisplayName(),
        message: giftMessage,
        pendingExternal: true,
        instructions: donationInstructions(selectedAmount, selectedMethod),
      },
    });
  };

  const handleOpenCheckout = async () => {
    if (!canContinue) return;
    if (selectedMethod === 'crypto') {
      if (publicConfig.cryptoAddress) {
        await copyText(publicConfig.cryptoAddress);
      }
      goPending();
      return;
    }
    if (!checkoutUrl) return;
    window.open(checkoutUrl, '_blank', 'noopener,noreferrer');
    goPending();
  };

  return (
    <div
      className="max-w-7xl mx-auto pb-[var(--spacing-space-xl)] flex flex-col relative px-4 md:px-8 xl:px-12"
      data-donate-url={publicConfig.donateWebUrl}
    >
      <div className="flex flex-col w-full">
        <div className="relative w-full space-y-[var(--spacing-space-3xl)] pb-[var(--spacing-space-2xl)]">
          <section
            aria-labelledby="donate-heading"
            className="relative isolate grid gap-8 overflow-hidden rounded-[1.75rem] border p-5 sm:p-8 lg:grid-cols-[1.05fr_0.95fr] lg:items-center lg:p-12"
            style={{
              backgroundColor: 'var(--color-surface-container-lowest)',
              backgroundImage:
                'radial-gradient(circle at 88% 18%, rgba(249, 171, 255, 0.14), transparent 34%), radial-gradient(circle at 6% 90%, rgba(33, 150, 243, 0.14), transparent 40%)',
              borderColor: 'rgba(137, 145, 157, 0.24)',
              boxShadow: '0 24px 80px rgba(0, 0, 0, 0.28)',
            }}
          >
            <div className="relative z-10">
              <div
                className="mb-5 inline-flex items-center gap-2 rounded-full border px-3.5 py-2 text-[10px] font-semibold uppercase tracking-[0.14em] sm:text-xs"
                style={{
                  backgroundColor: 'rgba(28, 27, 27, 0.82)',
                  borderColor: 'rgba(249, 171, 255, 0.2)',
                  color: 'var(--color-secondary)',
                }}
              >
                <MaterialIcon icon="volunteer_activism" className="text-base" />
                Community-supported open source
              </div>
              <h1
                id="donate-heading"
                className="max-w-[13ch] text-[clamp(2.5rem,5.6vw,4.5rem)] font-bold leading-[1.04] tracking-[-0.05em]"
                style={{ fontFamily: 'var(--font-display)' }}
              >
                Keep every voice{' '}
                <span
                  className="bg-clip-text text-transparent"
                  style={{
                    backgroundImage:
                      'linear-gradient(100deg, var(--color-primary), #d5b3ff 55%, var(--color-secondary))',
                  }}
                >
                  in the story.
                </span>
              </h1>
              <p
                className="mt-5 max-w-xl text-sm leading-relaxed sm:text-base"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                Help keep open-source captioning and regional speech tools
                accessible to creators. Choose a one-time contribution in USD;
                payment is handled by the external provider you select.
              </p>
              <div className="mt-6 flex flex-wrap gap-3">
                <a
                  href="#contribution-options"
                  className="inline-flex min-h-11 items-center justify-center gap-2 rounded-full px-5 py-2.5 text-sm font-bold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
                  style={{
                    backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
                    color: '#ffffff',
                  }}
                >
                  Choose a contribution
                  <MaterialIcon icon="arrow_downward" className="text-base" />
                </a>
                <span
                  className="inline-flex min-h-11 items-center gap-2 rounded-full border px-4 py-2.5 text-xs font-semibold"
                  style={{
                    borderColor: 'rgba(191, 199, 212, 0.2)',
                    color: 'var(--color-on-surface-variant)',
                  }}
                >
                  <MaterialIcon
                    icon="payments"
                    className="text-base"
                    style={{ color: 'var(--color-tertiary)' }}
                  />
                  Amounts shown in USD
                </span>
              </div>
            </div>

            <div
              aria-hidden="true"
              className="relative mx-auto w-full max-w-[31rem] rounded-2xl border p-5 sm:p-6 lg:justify-self-end"
              style={{
                backgroundColor: 'rgba(20, 20, 20, 0.88)',
                borderColor: 'rgba(191, 199, 212, 0.17)',
                boxShadow: '0 20px 60px rgba(0, 0, 0, 0.28)',
              }}
            >
              <div className="flex items-start justify-between gap-3">
                <div>
                  <p
                    className="text-[10px] font-semibold uppercase tracking-[0.16em]"
                    style={{ color: 'var(--color-primary)' }}
                  >
                    Voices worth supporting
                  </p>
                  <p className="mt-2 text-lg font-semibold">Speech belongs to everyone.</p>
                </div>
                <MaterialIcon
                  icon="record_voice_over"
                  className="text-2xl"
                  style={{ color: 'var(--color-secondary)' }}
                />
              </div>
              <div className="mt-5 space-y-2">
                {[
                  ['Shona', 'translate'],
                  ['isiZulu', 'language'],
                  ['Sepedi', 'graphic_eq'],
                ].map(([language, icon], index) => (
                  <div
                    key={language}
                    className="flex items-center justify-between rounded-xl border px-3.5 py-3"
                    style={{
                      backgroundColor: 'var(--color-surface-container-low)',
                      borderColor: 'rgba(137, 145, 157, 0.16)',
                    }}
                  >
                    <span className="flex items-center gap-3">
                      <MaterialIcon
                        icon={icon}
                        className="text-lg"
                        style={{
                          color: [
                            'var(--color-primary)',
                            'var(--color-secondary)',
                            'var(--color-tertiary)',
                          ][index],
                        }}
                      />
                      <span className="text-sm font-medium">{language}</span>
                    </span>
                    <span className="flex items-center gap-1">
                      {[12, 20, 14, 24, 16, 21, 11].map((height, bar) => (
                        <span
                          key={bar}
                          className="w-1 rounded-full"
                          style={{
                            height: `${height}px`,
                            backgroundColor:
                              index === 0
                                ? 'var(--color-primary-container)'
                                : index === 1
                                  ? 'var(--color-secondary)'
                                  : 'var(--color-tertiary)',
                            opacity: 0.8,
                          }}
                        />
                      ))}
                    </span>
                  </div>
                ))}
              </div>
              <p
                className="mt-4 flex items-center gap-2 text-xs"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                <MaterialIcon
                  icon="open_in_new"
                  className="text-base"
                  style={{ color: 'var(--color-tertiary)' }}
                />
                Payments happen off-site; this page never marks them as settled.
              </p>
            </div>
          </section>

          {/* STEP 01: Fuel Tier Selection */}
          <section id="contribution-options" className="w-full scroll-mt-24">
            <div className="flex items-center justify-between mb-[var(--spacing-space-lg)]">
              <div>
                <span
                  className="uppercase tracking-wider"
                  style={{ fontFamily: 'var(--font-body)', fontSize: 'var(--text-caption-code)', color: 'var(--color-on-surface-variant)' }}
                >
                  Step 01
                </span>
                <h2
                  className="tracking-tight font-semibold"
                  style={{ fontFamily: 'var(--font-display)', fontSize: 'var(--text-headline-md)', color: 'var(--color-on-surface)' }}
                >
                  Choose what to fuel
                </h2>
              </div>
              <div
                className="hidden sm:flex items-center gap-[var(--spacing-space-xs)] px-[var(--spacing-space-md)] py-[var(--spacing-space-xxs)] rounded-full"
                style={{
                  backgroundColor: 'var(--color-surface-container-low)',
                  fontFamily: 'var(--font-body)',
                  fontSize: 'var(--text-caption-code)',
                  color: 'var(--color-on-surface-variant)'
                }}
              >
                <span className="w-2 h-2 rounded-full" style={{ backgroundColor: 'var(--color-tertiary)' }}></span>
                One-time contributions · USD
              </div>
            </div>

            <DonationAmountSelector
              selectedTier={selectedTier}
              selectedAmount={selectedAmount}
              customAmount={customAmount}
              giftMessage={giftMessage}
              onSelectTier={handleSelectTier}
              onCustomAmountChange={handleCustomAmountChange}
              onGiftMessageChange={setGiftMessage}
            />
          </section>

          {/* STEP 02: Payment Method Selector */}
          <section className="w-full mb-[var(--spacing-space-3xl)]">
            <div className="mb-[var(--spacing-space-xl)]">
              <span
                className="uppercase tracking-wider"
                style={{ fontFamily: 'var(--font-body)', fontSize: 'var(--text-caption-code)', color: 'var(--color-on-surface-variant)' }}
              >
                Step 02
              </span>
              <h2
                className="tracking-tight font-semibold"
                style={{ fontFamily: 'var(--font-display)', fontSize: 'var(--text-headline-xl)', color: 'var(--color-on-surface)' }}
              >
                Select Secure Payment Method
              </h2>
              <p
                className="mt-[var(--spacing-space-xxs)]"
                style={{ fontFamily: 'var(--font-body)', fontSize: 'var(--text-body-md)', color: 'var(--color-on-surface-variant)' }}
              >
                Public checkout links only. Empty rails stay disabled until a URL or address is published.
              </p>
            </div>

            <PaymentMethodSelector
              selectedMethod={selectedMethod}
              onSelectMethod={setSelectedMethod}
            />
          </section>

          {/* STEP 03: Final Contribution Confirmation Action Box */}
          <section className="w-full mb-[var(--spacing-space-3xl)]">
            <div
              className="p-[var(--spacing-space-xl)] rounded-2xl shadow-2xl relative overflow-hidden border flex flex-col lg:flex-row items-center justify-between gap-[var(--spacing-space-xl)]"
              style={{
                backgroundColor: 'var(--color-surface-container-low)',
                borderColor: 'var(--color-surface-container-high)'
              }}
            >
              <div
                className="absolute inset-0 pointer-events-none"
                style={{ backgroundImage: 'linear-gradient(to right, rgba(33, 150, 243, 0.08), transparent, rgba(134, 3, 156, 0.08))' }}
              ></div>

              {/* Left Side: Summary info */}
              <div className="flex flex-col gap-2 relative z-10 w-full lg:w-auto">
                <div className="flex flex-wrap items-center gap-2">
                  <span
                    className="px-3 py-1 rounded-full text-xs font-bold uppercase tracking-wider"
                    style={{ backgroundColor: 'var(--color-primary-container)', color: 'var(--color-on-primary)' }}
                  >
                    External checkout
                  </span>
                  {!online && (
                    <span
                      data-testid="offline-banner"
                      className="text-xs font-medium"
                      style={{ color: 'var(--color-attention-yellow)' }}
                    >
                      You appear offline. Copy instructions and open checkout when you have a connection.
                    </span>
                  )}
                  {online && !methodEnabled && (
                    <span className="text-xs" style={{ color: 'var(--color-on-surface-variant)' }}>
                      No public checkout link is configured for this rail yet.
                    </span>
                  )}
                </div>

                <div className="flex items-baseline gap-3">
                  <span className="text-4xl font-extrabold" style={{ fontFamily: 'var(--font-display)', color: 'var(--color-on-surface)' }}>
                    ${selectedAmount}.00 USD
                  </span>
                  <span className="text-sm font-semibold" style={{ color: 'var(--color-primary)' }}>
                    {getTierDisplayName()}
                  </span>
                </div>

                <p className="text-xs max-w-xl" style={{ color: 'var(--color-on-surface-variant)' }}>
                  Selected rail: <strong style={{ color: 'var(--color-on-surface)' }}>{getMethodDisplayName()}</strong>
                  {giftMessage ? ` • Shout-out note attached` : ''}
                </p>
              </div>

              {/* Right Side: Big CTA Button */}
              <div className="flex flex-col sm:flex-row items-stretch sm:items-center gap-3 relative z-10 w-full lg:w-auto min-w-0">
                <button
                  type="button"
                  id="copy-instructions-btn"
                  onClick={handleCopyInstructions}
                  className="w-full sm:w-auto px-6 py-3 rounded-full font-semibold flex items-center justify-center gap-2 cursor-pointer shrink-0"
                  style={{
                    backgroundColor: 'var(--color-surface-container-high)',
                    color: 'var(--color-on-surface)',
                    fontFamily: 'var(--font-body)',
                    fontSize: 'var(--text-label-lg)',
                  }}
                >
                  <MaterialIcon icon={copied ? 'check' : 'content_copy'} className="text-[18px]" />
                  <span>{copied ? 'Copied' : 'Copy instructions'}</span>
                </button>
                <button
                  type="button"
                  id="confirm-donation-btn"
                  onClick={handleOpenCheckout}
                  disabled={!canContinue}
                  className="w-full sm:w-auto px-8 py-4 rounded-full font-bold shadow-[0_4px_24px_rgba(33,150,243,0.4)] transition-all duration-200 flex items-center justify-center gap-3 shrink-0 disabled:opacity-50 disabled:cursor-not-allowed disabled:hover:scale-100"
                  style={{
                    backgroundImage: 'linear-gradient(to right, var(--color-primary-container), var(--color-secondary))',
                    color: 'var(--color-on-primary)',
                    fontFamily: 'var(--font-display)',
                    fontSize: 'var(--text-headline-sm)',
                    cursor: canContinue ? 'pointer' : 'not-allowed',
                  }}
                >
                  <MaterialIcon icon="open_in_new" className="text-[22px]" />
                  <span>Open external checkout • ${selectedAmount}.00</span>
                </button>
              </div>
            </div>
          </section>

        </div>
      </div>
    </div>
  );
};
