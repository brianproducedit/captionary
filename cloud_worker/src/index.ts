import { errorResponse, handleCorsPreflight, jsonResponse } from './cors';
import {
  handleActivateEntitlement,
  handleEntitlementStatus,
  handleRecoverEntitlement,
} from './entitlements';
import {
  handleCheckoutStatus,
  handleCreateCheckout,
  handlePayonifyWebhook,
} from './payonify';
import { handleCloudTranscribe } from './transcribe';
import type { Env } from './types';

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === 'OPTIONS') {
      return handleCorsPreflight(request);
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, '') || '/';

    try {
      if (path === '/health' && request.method === 'GET') {
        return jsonResponse(request, {
          ok: true,
          service: 'captionary-api',
          version: '1.0.0',
        });
      }

      if (path === '/api/entitlements/activate') {
        if (request.method !== 'POST') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleActivateEntitlement(request, env);
      }

      if (path === '/api/entitlements/status') {
        if (request.method !== 'GET') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleEntitlementStatus(request, env);
      }

      if (path === '/api/entitlements/recover') {
        if (request.method !== 'POST') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleRecoverEntitlement(request, env);
      }

      if (path === '/api/checkout/create') {
        if (request.method !== 'POST') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleCreateCheckout(request, env);
      }

      if (path === '/api/checkout/status') {
        if (request.method !== 'GET') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleCheckoutStatus(request, env);
      }

      if (path === '/api/webhooks/payonify') {
        if (request.method !== 'POST') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handlePayonifyWebhook(request, env);
      }

      if (path === '/api/transcribe') {
        if (request.method !== 'POST') {
          return errorResponse(request, 'Method not allowed.', 405);
        }
        return await handleCloudTranscribe(request, env);
      }

      return errorResponse(request, 'Not found.', 404, 'NOT_FOUND');
    } catch (err) {
      console.error('Unhandled worker error:', err);
      return errorResponse(
        request,
        'Internal server error.',
        500,
        'INTERNAL_ERROR',
      );
    }
  },
};
