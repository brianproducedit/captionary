import React from 'react';
import { Link } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';

export const TermsPrivacyPage: React.FC = () => {
  return (
    <div
      className="max-w-4xl mx-auto pb-[var(--spacing-space-2xl)] pt-10 space-y-8"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <div className="space-y-3">
        <div
          className="inline-flex items-center gap-2 px-3 py-1 rounded-full text-xs font-semibold uppercase"
          style={{
            backgroundColor: 'rgba(66, 165, 71, 0.14)',
            color: 'var(--color-tertiary)',
          }}
        >
          <MaterialIcon icon="verified_user" className="text-base" />
          Privacy & Terms
        </div>
        <h1
          style={{
            fontFamily: 'var(--font-display)',
            fontSize: 'var(--text-headline-xl)',
            color: 'var(--color-on-surface)',
          }}
        >
          How Captionary Handles Your Audio & Passes
        </h1>
        <p
          className="text-sm leading-relaxed"
          style={{ color: 'var(--color-on-surface-variant)' }}
        >
          Captionary is designed to collect the minimum data needed to deliver
          captions and verify paid Pro passes.
        </p>
      </div>

      <div
        className="rounded-lg p-6 space-y-5 text-sm leading-relaxed"
        style={{
          backgroundColor: '#141414',
          border: '1px solid var(--color-outline-variant)',
          color: 'var(--color-on-surface-variant)',
        }}
      >
        <section className="space-y-1.5">
          <h2 className="text-base font-semibold text-white">
            1. On-Device Mode (Free)
          </h2>
          <p>
            When you use on-device Whisper, your video and audio never leave
            your phone. Only model downloads are fetched from our public CDN.
          </p>
        </section>

        <section className="space-y-1.5">
          <h2 className="text-base font-semibold text-white">
            2. Cloud AI Pro Transcription
          </h2>
          <p>
            When you explicitly select Cloud AI Pro, Captionary extracts a
            compressed audio track on your phone and sends only that audio chunk
            over HTTPS to our Cloudflare Worker, which runs inference on
            Cloudflare Workers AI (Whisper Large v3 Turbo). Original video files
            are never uploaded, and audio payloads are not stored in R2, D1, or
            logs.
          </p>
        </section>

        <section className="space-y-1.5">
          <h2 className="text-base font-semibold text-white">
            3. Accountless Passes & Recovery Keys
          </h2>
          <p>
            We do not require a username, email address, or password. Each paid
            pass issues a Sync Code and a one-time Recovery Key (stored only as
            a cryptographic hash). Keep your Recovery Key somewhere safe outside
            your phone — if you lose both your phone and your Recovery Key,
            accountless recovery is not possible.
          </p>
        </section>

        <section className="space-y-1.5">
          <h2 className="text-base font-semibold text-white">
            4. Fair-Use Allowances & Manual Renewal
          </h2>
          <p>
            Passes activate when you redeem your Sync Code on a device and
            expire automatically after 24 hours, 30 days, or 365 days (manual
            renewal only — no surprise auto-charges). If you reach a daily or
            monthly Cloud AI allowance, you can still use unlimited on-device
            Whisper immediately.
          </p>
        </section>
      </div>

      <div className="flex items-center gap-4">
        <Link
          to="/upgrade"
          className="px-6 py-3 rounded-full text-sm font-semibold"
          style={{
            backgroundImage:
              'linear-gradient(to right, var(--color-primary-container), #673AB7)',
            color: 'var(--color-on-primary)',
          }}
        >
          View Cloud Pro Plans
        </Link>
        <Link
          to="/download"
          className="px-6 py-3 rounded-full text-sm font-medium"
          style={{
            backgroundColor: 'var(--color-surface-container-high)',
            color: 'var(--color-on-surface)',
          }}
        >
          Download APK
        </Link>
      </div>
    </div>
  );
};

