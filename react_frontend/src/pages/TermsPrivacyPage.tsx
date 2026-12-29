import React from 'react';
import { Link } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';

export const TermsPrivacyPage: React.FC = () => {
  return (
    <div
      className="max-w-6xl mx-auto space-y-10 pb-[var(--spacing-space-3xl)] pt-6 sm:space-y-12 sm:pt-10"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <header
        className="relative overflow-hidden rounded-[1.75rem] border p-5 sm:p-8 lg:p-10"
        style={{
          backgroundColor: 'var(--color-surface-container-lowest)',
          backgroundImage:
            'radial-gradient(circle at 90% 5%, rgba(120, 220, 119, 0.12), transparent 35%), linear-gradient(115deg, rgba(33, 150, 243, 0.08), transparent 60%)',
          borderColor: 'rgba(137, 145, 157, 0.24)',
        }}
      >
        <div
          className="inline-flex items-center gap-2 rounded-full border px-3 py-1.5 text-xs font-semibold uppercase tracking-wider"
          style={{
            backgroundColor: 'rgba(120, 220, 119, 0.08)',
            borderColor: 'rgba(120, 220, 119, 0.2)',
            color: 'var(--color-tertiary)',
          }}
        >
          <MaterialIcon icon="verified_user" className="text-base" />
          Privacy & terms
        </div>
        <h1
          className="mt-5 max-w-3xl text-[clamp(2rem,4vw,3.5rem)] font-bold leading-tight tracking-tight"
          style={{
            fontFamily: 'var(--font-display)',
            color: 'var(--color-on-surface)',
          }}
        >
          How Captionary Handles Your Audio & Passes
        </h1>
        <p
          className="mt-4 max-w-2xl text-sm leading-relaxed sm:text-base"
          style={{ color: 'var(--color-on-surface-variant)' }}
        >
          A plain-language guide to what stays on your device, what you choose
          to send for Cloud AI, and how accountless Pro access works.
        </p>
        <div className="mt-6 flex flex-wrap gap-2 text-xs">
          {[
            ['smartphone', 'Local by default'],
            ['cloud_done', 'Cloud is opt-in'],
            ['key', 'Recovery stays with you'],
          ].map(([icon, text]) => (
            <span
              key={text}
              className="inline-flex items-center gap-1.5 rounded-full border px-3 py-2"
              style={{
                backgroundColor: 'rgba(28, 27, 27, 0.72)',
                borderColor: 'rgba(191, 199, 212, 0.14)',
                color: 'var(--color-on-surface-variant)',
              }}
            >
              <MaterialIcon
                icon={icon}
                className="text-base"
                style={{ color: 'var(--color-primary)' }}
              />
              {text}
            </span>
          ))}
        </div>
      </header>

      <div className="grid gap-6 lg:grid-cols-[15rem_minmax(0,1fr)] lg:gap-10">
        <aside className="h-fit rounded-2xl border p-5 lg:sticky lg:top-28"
          style={{
            backgroundColor: 'var(--color-surface-container-low)',
            borderColor: 'rgba(137, 145, 157, 0.2)',
          }}>
          <p className="text-xs font-semibold uppercase tracking-[0.14em]"
            style={{ color: 'var(--color-primary)' }}>
            On this page
          </p>
          <nav aria-label="Privacy and terms sections" className="mt-3 space-y-1">
            {[
              ['on-device', 'On-device mode'],
              ['cloud-ai', 'Cloud AI Pro'],
              ['recovery', 'Passes & recovery'],
              ['allowances', 'Usage & renewal'],
            ].map(([id, label], index) => (
              <a
                key={id}
                href={`#${id}`}
                className="flex items-center gap-3 rounded-lg px-2.5 py-2 text-sm transition-colors hover:bg-white/5 focus-visible:outline-2 focus-visible:outline-[var(--color-primary)]"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                <span className="font-mono text-[10px]"
                  style={{ color: 'var(--color-secondary)' }}>
                  0{index + 1}
                </span>
                {label}
              </a>
            ))}
          </nav>
          <div className="mt-5 border-t border-white/10 pt-4">
            <p className="text-xs leading-relaxed"
              style={{ color: 'var(--color-on-surface-variant)' }}>
              Cloud processing is optional. The free on-device workflow remains
              available when you reach a Pro allowance.
            </p>
          </div>
        </aside>

        <article className="space-y-4">
          <section
            id="on-device"
            className="scroll-mt-28 rounded-2xl border p-5 sm:p-7"
            style={{
              backgroundColor: 'var(--color-surface-container-low)',
              borderColor: 'rgba(137, 145, 157, 0.2)',
            }}
          >
            <div className="flex items-start gap-4">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl"
                style={{ backgroundColor: 'rgba(120, 220, 119, 0.1)', color: 'var(--color-tertiary)' }}>
                <MaterialIcon icon="smartphone" className="text-xl" />
              </div>
              <div className="space-y-2">
                <p className="text-[10px] font-semibold uppercase tracking-[0.15em]"
                  style={{ color: 'var(--color-tertiary)' }}>01 · Free mode</p>
                <h2 className="text-lg font-semibold sm:text-xl"
                  style={{ fontFamily: 'var(--font-display)' }}>
                  On-Device Mode (Free)
                </h2>
                <p className="text-sm leading-relaxed"
                  style={{ color: 'var(--color-on-surface-variant)' }}>
                  When you use on-device Whisper, your video and audio never leave
                  your phone. Only model downloads are fetched from our public CDN.
                </p>
              </div>
            </div>
          </section>

          <section
            id="cloud-ai"
            className="scroll-mt-28 rounded-2xl border p-5 sm:p-7"
            style={{
              backgroundColor: 'var(--color-surface-container-low)',
              borderColor: 'rgba(137, 145, 157, 0.2)',
            }}
          >
            <div className="flex items-start gap-4">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl"
                style={{ backgroundColor: 'rgba(33, 150, 243, 0.12)', color: 'var(--color-primary)' }}>
                <MaterialIcon icon="cloud_upload" className="text-xl" />
              </div>
              <div className="space-y-2">
                <p className="text-[10px] font-semibold uppercase tracking-[0.15em]"
                  style={{ color: 'var(--color-primary)' }}>02 · Only when selected</p>
                <h2 className="text-lg font-semibold sm:text-xl"
                  style={{ fontFamily: 'var(--font-display)' }}>
                  Cloud AI Pro Transcription
                </h2>
                <p className="text-sm leading-relaxed"
                  style={{ color: 'var(--color-on-surface-variant)' }}>
                  When you explicitly select Cloud AI Pro, Captionary extracts a
                  compressed audio track on your phone and sends only that audio
                  chunk over HTTPS to our Cloudflare Worker, which runs inference
                  on Cloudflare Workers AI (Whisper Large v3 Turbo). Original video
                  files are never uploaded, and audio payloads are not stored in
                  R2, D1, or logs.
                </p>
              </div>
            </div>
          </section>

          <section
            id="recovery"
            className="scroll-mt-28 rounded-2xl border p-5 sm:p-7"
            style={{
              backgroundColor: 'var(--color-surface-container-low)',
              borderColor: 'rgba(137, 145, 157, 0.2)',
            }}
          >
            <div className="flex items-start gap-4">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl"
                style={{ backgroundColor: 'rgba(249, 171, 255, 0.1)', color: 'var(--color-secondary)' }}>
                <MaterialIcon icon="key" className="text-xl" />
              </div>
              <div className="space-y-2">
                <p className="text-[10px] font-semibold uppercase tracking-[0.15em]"
                  style={{ color: 'var(--color-secondary)' }}>03 · No account required</p>
                <h2 className="text-lg font-semibold sm:text-xl"
                  style={{ fontFamily: 'var(--font-display)' }}>
                  Accountless Passes & Recovery Keys
                </h2>
                <p className="text-sm leading-relaxed"
                  style={{ color: 'var(--color-on-surface-variant)' }}>
                  We do not require a username, email address, or password. Each
                  paid pass issues a Sync Code and a one-time Recovery Key (stored
                  only as a cryptographic hash). Keep your Recovery Key somewhere
                  safe outside your phone — if you lose both your phone and your
                  Recovery Key, accountless recovery is not possible.
                </p>
              </div>
            </div>
          </section>

          <section
            id="allowances"
            className="scroll-mt-28 rounded-2xl border p-5 sm:p-7"
            style={{
              backgroundColor: 'var(--color-surface-container-low)',
              borderColor: 'rgba(137, 145, 157, 0.2)',
            }}
          >
            <div className="flex items-start gap-4">
              <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl"
                style={{ backgroundColor: 'rgba(255, 193, 7, 0.1)', color: 'var(--color-attention-yellow)' }}>
                <MaterialIcon icon="schedule" className="text-xl" />
              </div>
              <div className="space-y-2">
                <p className="text-[10px] font-semibold uppercase tracking-[0.15em]"
                  style={{ color: 'var(--color-attention-yellow)' }}>04 · No automatic billing</p>
                <h2 className="text-lg font-semibold sm:text-xl"
                  style={{ fontFamily: 'var(--font-display)' }}>
                  Fair-Use Allowances & Manual Renewal
                </h2>
                <p className="text-sm leading-relaxed"
                  style={{ color: 'var(--color-on-surface-variant)' }}>
                  Passes activate when you redeem your Sync Code on a device and
                  expire automatically after 24 hours, 30 days, or 365 days
                  (manual renewal only — no surprise auto-charges). If you reach a
                  daily or monthly Cloud AI allowance, you can still use unlimited
                  on-device Whisper immediately.
                </p>
              </div>
            </div>
          </section>
        </article>
      </div>

      <footer
        className="flex flex-col gap-4 rounded-2xl border p-5 sm:flex-row sm:items-center sm:justify-between sm:p-6"
        style={{
          backgroundColor: 'var(--color-surface-container-lowest)',
          borderColor: 'rgba(137, 145, 157, 0.2)',
        }}
      >
        <p className="text-sm" style={{ color: 'var(--color-on-surface-variant)' }}>
          Want to try it first? Start with the Android app—no email account needed.
        </p>
        <div className="flex flex-wrap gap-3">
          <Link
            to="/upgrade"
            className="rounded-full px-5 py-2.5 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
            style={{
              backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
              color: '#ffffff',
            }}
          >
            View Cloud Pro
          </Link>
          <Link
            to="/download"
            className="rounded-full border px-5 py-2.5 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
            style={{
              borderColor: 'rgba(191, 199, 212, 0.24)',
              color: 'var(--color-on-surface)',
            }}
          >
            Download APK
          </Link>
        </div>
      </footer>
    </div>
  );
};

