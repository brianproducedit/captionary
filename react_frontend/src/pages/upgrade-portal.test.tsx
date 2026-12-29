import '@testing-library/jest-dom/vitest';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { MemoryRouter } from 'react-router-dom';
import App from '../App';

afterEach(() => {
  cleanup();
  window.localStorage.clear();
  window.sessionStorage.clear();
  vi.unstubAllGlobals();
});

describe('react portal & upgrade flow', () => {
  it('renders clean product landing page at / with navigation links', () => {
    render(
      <MemoryRouter initialEntries={['/']}>
        <App />
      </MemoryRouter>,
    );

    expect(
      screen.getByRole('heading', {
        level: 1,
        name: /Make every word impossible to miss/i,
      }),
    ).toBeInTheDocument();
    expect(screen.getByRole('link', { name: /Get Captionary/i })).toHaveAttribute(
      'href',
      '/download',
    );
    expect(screen.getByRole('link', { name: /Explore Cloud Pro/i })).toHaveAttribute(
      'href',
      '/upgrade',
    );
    expect(screen.getByText('Pro prices in USD')).toBeInTheDocument();
    expect(screen.getByText('$19.99 USD')).toBeInTheDocument();
  });

  it('renders Privacy & Terms page at /terms', () => {
    render(
      <MemoryRouter initialEntries={['/terms']}>
        <App />
      </MemoryRouter>,
    );

    expect(
      screen.getByText(/How Captionary Handles Your Audio & Passes/i),
    ).toBeInTheDocument();
    expect(screen.getByText(/Cloud AI Pro Transcription/i)).toBeInTheDocument();
  });

  it('pre-fills deviceId and tier from query params and validates missing deviceId', async () => {
    render(
      <MemoryRouter initialEntries={['/upgrade?tier=pass365d&deviceId=dev_abc12345']}>
        <App />
      </MemoryRouter>,
    );

    expect(screen.getByDisplayValue('dev_abc12345')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /365-Day Cloud Pro/i })).toHaveAttribute(
      'aria-pressed',
      'true',
    );
    const selectedPlan = screen.getByRole('article', { name: '365-Day Cloud Pro' });
    expect(within(selectedPlan).getByText('Secure hosted payment')).toBeInTheDocument();
    expect(within(selectedPlan).getByText('Your order')).toBeInTheDocument();
    expect(
      within(selectedPlan).getByRole('button', { name: /Pay with Payonify/i }),
    ).toBeInTheDocument();
  });

  it('shows validation error when deviceId is empty', async () => {
    render(
      <MemoryRouter initialEntries={['/upgrade']}>
        <App />
      </MemoryRouter>,
    );

    fireEvent.click(screen.getByRole('button', { name: /Pay with Payonify/i }));
    expect(
      await screen.findByText(/Enter your Device ID from the Captionary app/i),
    ).toBeInTheDocument();
  });

  it('posts checkout creation, stores claimToken and redirects to checkoutUrl', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_123',
        sessionId: 'cs_123',
        claimToken: 'claim_secret_abc',
        checkoutUrl: 'https://checkout.payonify.com/cs_123',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    const assignMock = vi.fn();
    vi.stubGlobal('location', { ...window.location, assign: assignMock });

    render(
      <MemoryRouter initialEntries={['/upgrade?deviceId=dev_xyz99999']}>
        <App />
      </MemoryRouter>,
    );

    fireEvent.click(screen.getByRole('button', { name: /Pay with Payonify/i }));

    await waitFor(() => {
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });
    const checkoutRequestUrl = new URL(String(fetchMock.mock.calls[0][0]));
    expect(checkoutRequestUrl.pathname).toBe('/api/checkout/create');
    expect(window.localStorage.getItem('captionary_claim_ord_123')).toBe(
      'claim_secret_abc',
    );
    expect(assignMock).toHaveBeenCalledWith('https://checkout.payonify.com/cs_123');
  });

  it('polls checkout status with claimToken and renders Sync Code + Recovery Key when paid', async () => {
    window.sessionStorage.setItem('captionary_claim_ord_paid_1', 'claim_secret_xyz');

    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_paid_1',
        status: 'paid',
        tier: 'pass30d',
        syncCode: 'CAP-BU9R-A33G',
        recoveryKey: 'CAP-REC-1111-2222-3333-4444',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    render(
      <MemoryRouter initialEntries={['/payment-confirmation?ref=ord_paid_1']}>
        <App />
      </MemoryRouter>,
    );

    expect(await screen.findByText('30-Day Creator Pass Unlocked')).toBeInTheDocument();
    expect(fetchMock.mock.calls[0][0]).toContain('claim=claim_secret_xyz');
    expect(screen.getByTestId('sync-code-value')).toHaveTextContent('CAP-BU9R-A33G');
    expect(screen.getByTestId('recovery-key-value')).toHaveTextContent(
      'CAP-REC-1111-2222-3333-4444',
    );
    expect(screen.getByRole('link', { name: /Open in Captionary App/i })).toHaveAttribute(
      'href',
      'captionary://activate?code=CAP-BU9R-A33G',
    );
  });

  it('reads a cross-tab claim token from localStorage and clears it after reveal', async () => {
    window.localStorage.setItem('captionary_claim_ord_shared_1', 'claim_secret_shared');

    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_shared_1',
        status: 'paid',
        tier: 'pass30d',
        syncCode: 'CAP-ABCD-EFGH',
        recoveryKey: 'CAP-REC-1111-2222-3333-4444',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    render(
      <MemoryRouter initialEntries={['/payment-confirmation?ref=ord_shared_1']}>
        <App />
      </MemoryRouter>,
    );

    expect(await screen.findByText('30-Day Creator Pass Unlocked')).toBeInTheDocument();
    expect(fetchMock.mock.calls[0][0]).toContain('claim=claim_secret_shared');
    expect(screen.getByTestId('sync-code-value')).toHaveTextContent('CAP-ABCD-EFGH');
    await waitFor(() => {
      expect(window.localStorage.getItem('captionary_claim_ord_shared_1')).toBeNull();
    });
  });

  it('explains when payment is confirmed but this origin has no claim token', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_paid_without_claim',
        status: 'paid',
        tier: 'pass30d',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    render(
      <MemoryRouter
        initialEntries={['/payment-confirmation?ref=ord_paid_without_claim']}
      >
        <App />
      </MemoryRouter>,
    );

    expect(await screen.findByRole('heading', { name: 'Payment confirmed' })).toBeInTheDocument();
    expect(
      screen.getByText(/Return to the same browser tab and site where you started checkout/i),
    ).toBeInTheDocument();
    expect(screen.queryByText(/Waiting for Payonify webhook confirmation/i)).not.toBeInTheDocument();
  });
});
