import React, { useEffect, useState } from 'react';
import { NavLink, useLocation } from 'react-router-dom';
import captionaryLogo from '../assets/images/captionary_logo.png';
import { MaterialIcon } from './MaterialIcon';

interface NavItem {
  label: string;
  path: string;
  icon: string;
}

const NAV_ITEMS: NavItem[] = [
  { label: 'Home', path: '/', icon: 'home' },
  { label: 'Download', path: '/download', icon: 'download' },
  { label: 'Cloud Pro', path: '/upgrade', icon: 'bolt' },
  { label: 'Donate', path: '/donate', icon: 'favorite' },
  { label: 'About', path: '/about', icon: 'info' },
];

export const DesktopNavbar: React.FC = () => {
  const location = useLocation();
  const [menuRoute, setMenuRoute] = useState<string | null>(null);
  const isMobileMenuOpen = menuRoute === location.pathname;

  const closeMobileMenu = () => setMenuRoute(null);
  const toggleMobileMenu = () =>
    setMenuRoute((prev) =>
      prev === location.pathname ? null : location.pathname,
    );

  useEffect(() => {
    document.body.style.overflow = isMobileMenuOpen ? 'hidden' : '';
    return () => {
      document.body.style.overflow = '';
    };
  }, [isMobileMenuOpen]);

  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && isMobileMenuOpen) setMenuRoute(null);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [isMobileMenuOpen]);

  const isNavActive = (path: string) => {
    if (path === '/donate') {
      return location.pathname === '/donate' || location.pathname === '/support';
    }
    return location.pathname === path;
  };

  return (
    <>
      <header
        className="fixed top-0 left-0 right-0 z-50 border-b"
        style={{
          backgroundColor: 'rgba(19, 19, 19, 0.92)',
          backdropFilter: 'blur(20px)',
          WebkitBackdropFilter: 'blur(20px)',
          borderColor: 'rgba(64, 71, 82, 0.35)',
        }}
      >
        <div className="h-16 sm:h-20 max-w-7xl mx-auto flex items-center justify-between px-4 sm:px-6 md:px-8 gap-3">
          <NavLink
            to="/"
            className="flex items-center gap-2.5 shrink-0 group focus:outline-none"
            aria-label="Captionary Home"
          >
            <img
              alt="Captionary logo"
              className="w-8 h-8 sm:w-9 sm:h-9 rounded-full object-cover border border-white/10"
              src={captionaryLogo}
            />
            <span
              className="tracking-tight font-bold text-lg sm:text-xl text-white group-hover:text-blue-300 transition-colors"
              style={{ fontFamily: 'var(--font-display)' }}
            >
              Captionary
            </span>
          </NavLink>

          <nav
            aria-label="Main navigation"
            className="hidden md:flex items-center rounded-full border p-1 shrink-0"
            style={{
              gap: 'var(--spacing-space-xs)',
              backgroundColor: 'var(--color-surface-container-low)',
              borderColor: 'rgba(64, 71, 82, 0.4)',
            }}
          >
            {NAV_ITEMS.map((item) => {
              const active = isNavActive(item.path);
              return (
                <NavLink
                  key={item.path}
                  to={item.path}
                  className="rounded-full px-4 py-1.5 transition-all text-sm font-medium"
                  style={{
                    fontFamily: 'var(--font-body)',
                    color: active
                      ? 'var(--color-on-surface)'
                      : 'var(--color-on-surface-variant)',
                    backgroundColor: active
                      ? 'var(--color-surface-container-highest)'
                      : 'transparent',
                    border: active
                      ? '1px solid rgba(158, 202, 255, 0.25)'
                      : '1px solid transparent',
                  }}
                >
                  {item.label}
                </NavLink>
              );
            })}
          </nav>

          <div className="flex items-center gap-2 shrink-0">
            <NavLink
              to="/download"
              className="hidden sm:inline-flex items-center gap-1.5 rounded-full px-4 py-2 text-xs font-semibold transition-transform hover:scale-[1.02]"
              style={{
                backgroundImage:
                  'linear-gradient(to right, var(--color-primary-container), #673AB7)',
                color: 'var(--color-on-primary)',
              }}
            >
              <MaterialIcon icon="download" className="text-sm" />
              Get App
            </NavLink>

            <button
              type="button"
              onClick={toggleMobileMenu}
              aria-label={isMobileMenuOpen ? 'Close menu' : 'Open menu'}
              aria-expanded={isMobileMenuOpen}
              className="md:hidden w-10 h-10 rounded-full flex items-center justify-center border border-white/15 text-white cursor-pointer"
              style={{ backgroundColor: 'var(--color-surface-container-high)' }}
            >
              <MaterialIcon
                icon={isMobileMenuOpen ? 'close' : 'menu'}
                className="text-xl"
              />
            </button>
          </div>
        </div>
      </header>

      {isMobileMenuOpen ? (
        <div
          className="fixed inset-0 z-40 pt-20 px-4 pb-8 md:hidden flex flex-col gap-2"
          style={{ backgroundColor: 'rgba(15, 15, 15, 0.98)' }}
        >
          {NAV_ITEMS.map((item) => {
            const active = isNavActive(item.path);
            return (
              <NavLink
                key={item.path}
                to={item.path}
                onClick={closeMobileMenu}
                className="flex items-center gap-3 px-4 py-3.5 rounded-lg text-base font-medium"
                style={{
                  backgroundColor: active
                    ? 'var(--color-surface-container-highest)'
                    : 'var(--color-surface-container-low)',
                  color: active
                    ? 'var(--color-on-surface)'
                    : 'var(--color-on-surface-variant)',
                }}
              >
                <MaterialIcon icon={item.icon} className="text-xl" />
                <span>{item.label}</span>
              </NavLink>
            );
          })}
        </div>
      ) : null}
    </>
  );
};
