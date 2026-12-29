import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { MemoryRouter } from 'react-router-dom';
import App from '../App';

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe('upgrade portal', () => {
  it('pre-fills deviceId and tier from query params and validates missing deviceId', async () => {
    render(
      <MemoryRouter initialEntries={['/upgrade?tier=pass24h&deviceId=dev_abc123']}>
        <App />
      </MemoryRouter>,
    );

    expect(screen.getByDisplayValue('dev_abc123')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /24-Hour Pass/i })).toHaveAttribute(
      'aria-pressed',
      'true',
    );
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

  it('posts checkout creation to api.captionary.co.zw and redirects to checkoutUrl', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_123',
        sessionId: 'cs_123',
        checkoutUrl: 'https://checkout.payonify.com/cs_123',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    const assignMock = vi.fn();
    vi.stubGlobal('location', { ...window.location, assign: assignMock });

    render(
      <MemoryRouter initialEntries={['/upgrade?deviceId=dev_xyz999']}>
        <App />
      </MemoryRouter>,
    );

    fireEvent.click(screen.getByRole('button', { name: /Pay with Payonify/i }));

    await waitFor(() => {
      expect(fetchMock).toHaveBeenCalledTimes(1);
    });
    expect(fetchMock.mock.calls[0][0]).toContain('/api/checkout/create');
    expect(assignMock).toHaveBeenCalledWith('https://checkout.payonify.com/cs_123');
  });

  it('polls checkout status on ?ref= and renders Sync Code + deep link when paid', async () => {
    const fetchMock = vi.fn().mockResolvedValue({
      ok: true,
      json: async () => ({
        ok: true,
        orderRef: 'ord_paid_1',
        status: 'paid',
        tier: 'creatorPro',
        syncCode: 'CAP-BU9R-A33G',
      }),
    });
    vi.stubGlobal('fetch', fetchMock);

    render(
      <MemoryRouter initialEntries={['/payment-confirmation?ref=ord_paid_1']}>
        <App />
      </MemoryRouter>,
    );

    expect(await screen.findByText('Creator Pro Unlocked')).toBeInTheDocument();
    expect(screen.getByTestId('sync-code-value')).toHaveTextContent('CAP-BU9R-A33G');
    expect(screen.getByRole('link', { name: /Open in Captionary App/i })).toHaveAttribute(
      'href',
      'captionary://activate?code=CAP-BU9R-A33G',
    );
  });
});

