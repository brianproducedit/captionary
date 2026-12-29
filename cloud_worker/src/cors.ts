const ALLOWED_ORIGINS = new Set([
  'https://captionary.co.zw',
  'https://www.captionary.co.zw',
  'https://captionary.pages.dev',
  'http://localhost:5173',
  'http://localhost:3000',
]);

export function getAllowedOrigin(origin: string | null): string | null {
  return origin && ALLOWED_ORIGINS.has(origin) ? origin : null;
}

export function buildCorsHeaders(request: Request): Headers {
  const headers = new Headers();
  const origin = request.headers.get('Origin');
  const allowedOrigin = getAllowedOrigin(origin);

  if (allowedOrigin) {
    headers.set('Access-Control-Allow-Origin', allowedOrigin);
    headers.set('Vary', 'Origin');
  } else if (!origin) {
    // Non-browser native mobile clients
    headers.set('Access-Control-Allow-Origin', '*');
  }

  headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  headers.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');
  headers.set('Access-Control-Max-Age', '86400');
  return headers;
}

export function handleCorsPreflight(request: Request): Response {
  return new Response(null, {
    status: 204,
    headers: buildCorsHeaders(request),
  });
}

export function jsonResponse(
  request: Request,
  body: unknown,
  status = 200,
): Response {
  const headers = buildCorsHeaders(request);
  headers.set('Content-Type', 'application/json; charset=utf-8');
  return new Response(JSON.stringify(body), { status, headers });
}

export function errorResponse(
  request: Request,
  message: string,
  status: number,
  code?: string,
): Response {
  return jsonResponse(
    request,
    { ok: false, error: message, ...(code ? { code } : {}) },
    status,
  );
}

