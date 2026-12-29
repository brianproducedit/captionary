import React from 'react';
import { NavLink } from 'react-router-dom';

export const Footer: React.FC = () => {
  return (
    <footer
      className="w-full border-t"
      style={{
        backgroundColor: 'var(--color-surface-container-lowest)',
        borderColor: 'rgba(64, 71, 82, 0.3)',
        padding: 'var(--spacing-space-xl) 0',
      }}
    >
      <div
        className="max-w-7xl mx-auto flex flex-col md:flex-row items-center justify-between gap-4"
        style={{
          paddingLeft: 'var(--spacing-margin-mobile)',
          paddingRight: 'var(--spacing-margin-mobile)',
        }}
      >
        <div className="flex flex-col text-center md:text-left gap-1">
          <div className="flex items-center justify-center md:justify-start gap-2">
            <span
              style={{
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-label-lg)',
                fontWeight: 500,
                color: 'var(--color-on-surface)',
              }}
            >
              Captionary
            </span>
            <span style={{ color: 'var(--color-outline-variant)' }}>•</span>
            <span
              style={{
                fontFamily: 'var(--font-body)',
                fontSize: 'var(--text-caption-code)',
                color: 'var(--color-on-surface-variant)',
              }}
            >
              AGPL-3.0
            </span>
          </div>
          <p
            style={{
              fontFamily: 'var(--font-body)',
              fontSize: 'var(--text-body-sm)',
              color: 'var(--color-on-surface-variant)',
            }}
          >
            Offline-first AI speech studio for creators.
          </p>
        </div>

        <nav
          aria-label="Footer navigation"
          className="flex flex-wrap items-center justify-center gap-5"
          style={{
            fontFamily: 'var(--font-body)',
            fontSize: 'var(--text-label-md)',
          }}
        >
          <NavLink to="/download" style={{ color: 'var(--color-on-surface-variant)' }}>
            Download APK
          </NavLink>
          <NavLink to="/upgrade" style={{ color: 'var(--color-on-surface-variant)' }}>
            Cloud Pro
          </NavLink>
          <NavLink to="/donate" style={{ color: 'var(--color-on-surface-variant)' }}>
            Donate
          </NavLink>
          <NavLink to="/about" style={{ color: 'var(--color-on-surface-variant)' }}>
            About
          </NavLink>
          <NavLink to="/terms" style={{ color: 'var(--color-on-surface-variant)' }}>
            Privacy & Terms
          </NavLink>
        </nav>
      </div>
    </footer>
  );
};
