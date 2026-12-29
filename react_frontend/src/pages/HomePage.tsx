import React from 'react';
import { Link } from 'react-router-dom';
import { MaterialIcon } from '../components/MaterialIcon';

const WORKFLOW_STEPS = [
  {
    icon: 'videocam',
    title: 'Bring in a clip',
    description:
      'Import a video from your phone and choose how its audio will be transcribed.',
  },
  {
    icon: 'graphic_eq',
    title: 'Create your captions',
    description:
      'Start with on-device Whisper, or opt into Cloud Pro Whisper Large v3 Turbo.',
  },
  {
    icon: 'movie_edit',
    title: 'Style and export',
    description:
      'Make the captions yours, then export a finished video back to your device.',
  },
];

const COMPARISON_ROWS = [
  {
    feature: 'On-device Whisper captions',
    free: 'Unlimited',
    pro: 'Unlimited',
  },
  {
    feature: 'Cloud AI (Whisper Large v3 Turbo)',
    free: '—',
    pro: '90 min / 24h · 300 min / 30d · 600 min/mo / 365d',
  },
  {
    feature: 'Export quality and watermark',
    free: '720p · Watermark',
    pro: 'Watermark-free 1080p by default · up to 4K if source permits',
  },
  {
    feature: 'Account / email required',
    free: 'No',
    pro: 'No (Sync Code + Recovery Key)',
  },
];

const WAVEFORM_BARS = [
  12, 21, 15, 27, 18, 30, 13, 23, 16, 29, 19, 12, 25, 16, 28, 14, 22, 11, 26,
  17, 30, 13, 20, 15, 27, 11, 23, 17, 29, 14, 21, 12,
];

export const HomePage: React.FC = () => {
  return (
    <div
      className="max-w-7xl mx-auto space-y-14 pb-[var(--spacing-space-3xl)] pt-6 sm:space-y-20 sm:pt-10"
      style={{
        paddingLeft: 'var(--spacing-margin-mobile)',
        paddingRight: 'var(--spacing-margin-mobile)',
      }}
    >
      <section
        aria-labelledby="home-heading"
        className="relative isolate overflow-hidden rounded-[1.75rem] border"
        style={{
          backgroundColor: 'var(--color-surface-container-lowest)',
          backgroundImage:
            'radial-gradient(circle at 82% 18%, rgba(134, 3, 156, 0.2), transparent 34%), radial-gradient(circle at 8% 0%, rgba(33, 150, 243, 0.16), transparent 34%)',
          borderColor: 'rgba(137, 145, 157, 0.25)',
          boxShadow: '0 24px 80px rgba(0, 0, 0, 0.32)',
        }}
      >
        <div className="grid items-center gap-10 p-5 sm:p-8 lg:grid-cols-[1.05fr_0.95fr] lg:gap-8 lg:p-12">
          <div className="relative z-10">
            <div
              className="mb-5 inline-flex items-center gap-2 rounded-full border px-3.5 py-2 text-[10px] font-semibold uppercase tracking-[0.14em] sm:text-xs"
              style={{
                backgroundColor: 'rgba(28, 27, 27, 0.8)',
                borderColor: 'rgba(158, 202, 255, 0.22)',
                color: 'var(--color-primary)',
              }}
            >
              <MaterialIcon icon="offline_bolt" className="text-base" />
              Android caption studio · Local-first
            </div>

            <h1
              id="home-heading"
              className="max-w-[16ch] text-[clamp(2.6rem,5.6vw,4rem)] font-bold leading-[1.04] tracking-[-0.055em]"
              style={{
                fontFamily: 'var(--font-display)',
                color: 'var(--color-on-surface)',
              }}
            >
              Make every word{' '}
              <span
                className="bg-clip-text text-transparent"
                style={{
                  backgroundImage:
                    'linear-gradient(100deg, var(--color-primary), #d5b3ff 55%, var(--color-secondary))',
                }}
              >
                impossible to miss.
              </span>
            </h1>

            <p
              className="mt-5 max-w-xl text-sm leading-relaxed sm:text-base"
              style={{ color: 'var(--color-on-surface-variant)' }}
            >
              Turn videos into captioned clips on Android. Start with free
              on-device transcription, then choose Cloud Pro when you want cloud
              AI and clean exports.
            </p>

            <div className="mt-7 flex flex-col gap-3 sm:flex-row">
              <Link
                to="/download"
                className="inline-flex min-h-12 items-center justify-center gap-2 rounded-full px-6 py-3 text-sm font-bold transition-transform hover:scale-[1.02] focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)] motion-reduce:transform-none motion-reduce:transition-none"
                style={{
                  backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
                  color: '#ffffff',
                  boxShadow: '0 10px 28px rgba(33, 150, 243, 0.24)',
                }}
              >
                <MaterialIcon icon="download" className="text-lg" />
                Get Captionary
              </Link>
              <Link
                to="/upgrade"
                className="inline-flex min-h-12 items-center justify-center gap-2 rounded-full border px-6 py-3 text-sm font-semibold transition-colors hover:bg-white/5 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)] motion-reduce:transition-none"
                style={{
                  borderColor: 'rgba(191, 199, 212, 0.28)',
                  color: 'var(--color-on-surface)',
                }}
              >
                <MaterialIcon icon="bolt" className="text-lg" />
                Explore Cloud Pro
              </Link>
            </div>

            <div
              className="mt-7 flex flex-wrap gap-x-5 gap-y-2 text-xs"
              style={{ color: 'var(--color-on-surface-variant)' }}
            >
              <span className="inline-flex items-center gap-1.5">
                <MaterialIcon
                  icon="check_circle"
                  className="text-base"
                  style={{ color: 'var(--color-tertiary)' }}
                />
                On-device by default
              </span>
              <span className="inline-flex items-center gap-1.5">
                <MaterialIcon
                  icon="check_circle"
                  className="text-base"
                  style={{ color: 'var(--color-tertiary)' }}
                />
                No email account
              </span>
              <span className="inline-flex items-center gap-1.5">
                <MaterialIcon
                  icon="check_circle"
                  className="text-base"
                  style={{ color: 'var(--color-tertiary)' }}
                />
                Pro prices in USD
              </span>
            </div>
          </div>

          <div
            aria-hidden="true"
            className="relative mx-auto w-full max-w-[34rem] lg:justify-self-end"
          >
            <div
              className="absolute -inset-5 rounded-[2rem] opacity-70"
              style={{
                background:
                  'radial-gradient(ellipse at center, rgba(33, 150, 243, 0.2), transparent 68%)',
              }}
              aria-hidden="true"
            />
            <div
              className="relative rounded-[1.5rem] border p-3 shadow-2xl sm:p-4"
              style={{
                backgroundColor: 'rgba(20, 20, 20, 0.94)',
                borderColor: 'rgba(191, 199, 212, 0.18)',
                boxShadow: '0 28px 70px rgba(0, 0, 0, 0.46)',
              }}
            >
              <div className="mb-3 flex items-center justify-between gap-3 px-1">
                <div className="flex items-center gap-2.5">
                  <div
                    className="flex h-9 w-9 items-center justify-center rounded-xl"
                    style={{
                      backgroundImage:
                        'linear-gradient(135deg, var(--color-primary-container), var(--color-secondary-container))',
                      color: 'var(--color-on-primary)',
                    }}
                  >
                    <MaterialIcon icon="closed_caption" className="text-xl" />
                  </div>
                  <div>
                    <p className="text-xs font-bold tracking-wide">CAPTIONARY</p>
                    <p
                      className="text-[10px]"
                      style={{ color: 'var(--color-on-surface-variant)' }}
                    >
                      Caption preview
                    </p>
                  </div>
                </div>
                <span
                  className="inline-flex items-center gap-1.5 rounded-full border px-2.5 py-1 text-[10px] font-semibold"
                  style={{
                    backgroundColor: 'rgba(120, 220, 119, 0.08)',
                    borderColor: 'rgba(120, 220, 119, 0.24)',
                    color: 'var(--color-tertiary)',
                  }}
                >
                  <MaterialIcon icon="check" className="text-sm" />
                  READY TO EXPORT
                </span>
              </div>

              <div
                className="relative flex aspect-[1.35/1] items-center justify-center overflow-hidden rounded-xl border"
                style={{
                  backgroundImage:
                    'linear-gradient(145deg, #10293f 0%, #23204b 50%, #633568 100%)',
                  borderColor: 'rgba(255, 255, 255, 0.08)',
                }}
              >
                <div
                  className="absolute -right-10 -top-20 h-56 w-56 rounded-full"
                  style={{
                    background:
                      'radial-gradient(circle, rgba(158, 202, 255, 0.34), transparent 68%)',
                  }}
                  aria-hidden="true"
                />
                <div
                  className="absolute -bottom-28 -left-10 h-64 w-64 rounded-full"
                  style={{
                    background:
                      'radial-gradient(circle, rgba(249, 171, 255, 0.24), transparent 68%)',
                  }}
                  aria-hidden="true"
                />
                <div
                  className="absolute left-[12%] top-[20%] h-24 w-24 rounded-full border border-white/10"
                  aria-hidden="true"
                />
                <div
                  className="absolute right-[18%] top-[15%] h-16 w-16 rounded-full border border-white/10"
                  aria-hidden="true"
                />
                <div
                  className="relative flex h-14 w-14 items-center justify-center rounded-full border border-white/30 bg-black/20 text-white backdrop-blur-sm"
                  aria-hidden="true"
                >
                  <MaterialIcon icon="play_arrow" className="text-3xl" />
                </div>

                <div className="absolute inset-x-3 bottom-3 flex flex-col items-center gap-2 sm:inset-x-5 sm:bottom-4">
                  <span
                    className="rounded-md px-3 py-1.5 text-center text-xs font-bold text-white shadow-lg sm:text-sm"
                    style={{ backgroundColor: 'rgba(10, 10, 10, 0.78)' }}
                  >
                    Make your story
                  </span>
                  <span
                    className="rounded-md px-3 py-1.5 text-center text-xs font-bold text-black shadow-lg sm:text-sm"
                    style={{ backgroundColor: 'var(--color-tertiary-fixed)' }}
                  >
                    impossible to miss.
                  </span>
                </div>
              </div>

              <div className="mt-3 rounded-xl border px-3 py-3 sm:px-4">
                <div className="mb-2 flex items-center justify-between text-[10px] font-semibold uppercase tracking-wider">
                  <span style={{ color: 'var(--color-on-surface-variant)' }}>
                    Audio to captions
                  </span>
                  <span style={{ color: 'var(--color-primary)' }}>00:08 / 00:24</span>
                </div>
                <div
                  className="flex h-8 items-center justify-between gap-1 overflow-hidden"
                  aria-hidden="true"
                >
                  {WAVEFORM_BARS.map((height, index) => (
                    <span
                      key={index}
                      className="w-1 shrink-0 rounded-full sm:w-1.5"
                      style={{
                        height: `${height}px`,
                        backgroundColor:
                          index < 12
                            ? 'var(--color-primary-container)'
                            : 'rgba(191, 199, 212, 0.28)',
                      }}
                    />
                  ))}
                </div>
              </div>
            </div>
            <div
              className="absolute -bottom-4 -left-3 hidden items-center gap-2 rounded-xl border px-3 py-2 text-xs font-semibold shadow-xl sm:flex"
              style={{
                backgroundColor: 'var(--color-surface-container-high)',
                borderColor: 'rgba(191, 199, 212, 0.2)',
                color: 'var(--color-on-surface)',
              }}
            >
              <MaterialIcon
                icon="lock"
                className="text-base"
                style={{ color: 'var(--color-tertiary)' }}
              />
              Your workflow, your choice
            </div>
          </div>
        </div>
      </section>

      <section aria-labelledby="workflow-heading">
        <div className="mb-6 flex flex-col gap-3 sm:mb-8 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <p
              className="text-xs font-semibold uppercase tracking-[0.16em]"
              style={{ color: 'var(--color-primary)' }}
            >
              Made for the way you create
            </p>
            <h2
              id="workflow-heading"
              className="mt-2 text-2xl font-semibold tracking-tight sm:text-3xl"
              style={{ fontFamily: 'var(--font-display)' }}
            >
              From raw clip to ready-to-share
            </h2>
          </div>
          <p
            className="max-w-md text-sm leading-relaxed"
            style={{ color: 'var(--color-on-surface-variant)' }}
          >
            Keep the creative work on your phone, with cloud processing there
              when you choose it.
          </p>
        </div>

        <div className="grid grid-cols-1 gap-4 md:grid-cols-3">
          {WORKFLOW_STEPS.map((step, index) => (
            <article
              key={step.title}
              className="rounded-2xl border p-5 sm:p-6"
              style={{
                backgroundColor: 'var(--color-surface-container-low)',
                borderColor: 'rgba(137, 145, 157, 0.22)',
              }}
            >
              <div className="mb-5 flex items-center justify-between">
                <div
                  className="flex h-11 w-11 items-center justify-center rounded-2xl"
                  style={{
                    backgroundColor: 'rgba(33, 150, 243, 0.12)',
                    color: 'var(--color-primary)',
                  }}
                >
                  <MaterialIcon icon={step.icon} className="text-2xl" />
                </div>
                <span
                  className="font-mono text-xs font-semibold tracking-widest"
                  style={{ color: 'rgba(191, 199, 212, 0.5)' }}
                >
                  0{index + 1}
                </span>
              </div>
              <h3
                className="text-lg font-semibold"
                style={{ fontFamily: 'var(--font-display)' }}
              >
                {step.title}
              </h3>
              <p
                className="mt-2 text-sm leading-relaxed"
                style={{ color: 'var(--color-on-surface-variant)' }}
              >
                {step.description}
              </p>
            </article>
          ))}
        </div>
      </section>

      <section
        aria-labelledby="plans-heading"
        className="overflow-hidden rounded-2xl border"
        style={{
          backgroundColor: 'var(--color-surface-container-lowest)',
          borderColor: 'rgba(137, 145, 157, 0.24)',
        }}
      >
        <div className="flex flex-col gap-4 border-b border-white/10 p-5 sm:flex-row sm:items-end sm:justify-between sm:p-7">
          <div>
            <p
              className="text-xs font-semibold uppercase tracking-[0.16em]"
              style={{ color: 'var(--color-secondary)' }}
            >
              Free to start · Pro when you need it
            </p>
            <h2
              id="plans-heading"
              className="mt-2 text-2xl font-semibold tracking-tight sm:text-3xl"
              style={{ fontFamily: 'var(--font-display)' }}
            >
              Your captions, your plan
            </h2>
            <p
              className="mt-2 max-w-2xl text-sm"
              style={{ color: 'var(--color-on-surface-variant)' }}
            >
              All Cloud Pro prices are in USD. Passes are one-time purchases with
              manual renewal.
            </p>
          </div>
          <Link
            to="/upgrade"
            className="inline-flex shrink-0 items-center gap-1 self-start text-sm font-semibold sm:self-auto"
            style={{ color: 'var(--color-primary)' }}
          >
            Compare plans
            <MaterialIcon icon="arrow_forward" className="text-base" />
          </Link>
        </div>

        <div className="p-5 sm:p-7">
          <div
            className="mb-2 hidden grid-cols-12 gap-3 px-3 text-[10px] font-semibold uppercase tracking-wider sm:grid"
            style={{ color: 'var(--color-on-surface-variant)' }}
          >
            <span className="col-span-5">Included</span>
            <span className="col-span-3">Free</span>
            <span className="col-span-4" style={{ color: 'var(--color-primary)' }}>
              Cloud Pro passes
            </span>
          </div>
          <div className="divide-y divide-white/10">
            {COMPARISON_ROWS.map((row) => (
              <div
                key={row.feature}
                className="grid grid-cols-1 gap-2 py-4 text-sm sm:grid-cols-12 sm:gap-3 sm:px-3"
              >
                <div className="font-medium sm:col-span-5">{row.feature}</div>
                <div
                  className="sm:col-span-3"
                  style={{ color: 'var(--color-on-surface-variant)' }}
                >
                  <span className="mr-1 font-semibold sm:hidden">Free:</span>
                  {row.free}
                </div>
                <div
                  className="font-medium sm:col-span-4"
                  style={{ color: 'var(--color-primary)' }}
                >
                  <span className="mr-1 font-semibold sm:hidden">Pro:</span>
                  {row.pro}
                </div>
              </div>
            ))}
          </div>

          <div
            className="mt-5 flex flex-col gap-3 rounded-xl border p-4 sm:flex-row sm:items-center sm:justify-between"
            style={{
              backgroundColor: 'rgba(33, 150, 243, 0.07)',
              borderColor: 'rgba(158, 202, 255, 0.18)',
            }}
          >
            <div className="flex items-start gap-3">
              <MaterialIcon
                icon="payments"
                className="mt-0.5 text-xl"
                style={{ color: 'var(--color-primary)' }}
              />
              <p className="text-sm leading-relaxed">
                Passes start at <strong>$0.99 USD</strong>; the 365-day pass is{' '}
                <strong>$19.99 USD</strong>.
              </p>
            </div>
            <Link
              to="/upgrade"
              className="inline-flex shrink-0 items-center justify-center gap-2 rounded-full px-5 py-2.5 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
              style={{
                backgroundColor: 'var(--color-surface-container-high)',
                color: 'var(--color-on-surface)',
              }}
            >
              View Cloud Pro
              <MaterialIcon icon="arrow_forward" className="text-base" />
            </Link>
          </div>
        </div>
      </section>

      <section
        className="flex flex-col items-start justify-between gap-5 rounded-2xl border p-5 sm:flex-row sm:items-center sm:p-7"
        style={{
          backgroundImage:
            'linear-gradient(110deg, rgba(33, 150, 243, 0.12), rgba(134, 3, 156, 0.12))',
          borderColor: 'rgba(158, 202, 255, 0.2)',
        }}
      >
        <div>
          <h2
            className="text-xl font-semibold tracking-tight sm:text-2xl"
            style={{ fontFamily: 'var(--font-display)' }}
          >
            Your next clip is ready for captions.
          </h2>
          <p
            className="mt-1 text-sm"
            style={{ color: 'var(--color-on-surface-variant)' }}
          >
            Get started on Android, free.
          </p>
        </div>
        <Link
          to="/download"
          className="inline-flex min-h-11 items-center justify-center gap-2 rounded-full px-5 py-2.5 text-sm font-bold focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-[var(--color-primary)]"
          style={{
            backgroundImage: 'linear-gradient(105deg, #006db5, #650879)',
            color: '#ffffff',
          }}
        >
          <MaterialIcon icon="download" className="text-lg" />
          Download Captionary
        </Link>
      </section>
    </div>
  );
};
