# Captionary web portal

The Captionary portal is a static React 19, TypeScript, and Vite single-page
application. It is deployed to Cloudflare Pages at
[captionary.co.zw](https://captionary.co.zw). It is not the Cloud Pro
transcription backend: that API runs separately in `cloud_worker/`.

## Routes

| Route | Purpose |
|---|---|
| `/` | Product home, workflow, and free/Pro comparison |
| `/download` | APK releases, architecture-specific downloads, and checksums |
| `/upgrade` | USD Cloud Pro passes and device-linked Payonify checkout |
| `/payment-confirmation` | Verifies order status and displays a Sync Code only after confirmation |
| `/donate` | Optional external contribution methods |
| `/about` | Project overview |
| `/terms` | Privacy and terms information |

`/downloads` redirects to `/download`, `/support` to `/donate`, and `/privacy` to
`/terms`. The `public/_redirects` file provides the SPA fallback needed by
Cloudflare Pages for direct navigation to client-side routes.

## Checkout and configuration

Cloud Pro checkout is created through the Worker API and completed on
Payonify's hosted checkout page; card/payment details and secret keys are never
handled by this frontend. Prices are displayed in USD. The confirmation page
polls the Worker and does not claim that a payment succeeded until the order is
verified.

Public browser configuration is defined in `src/config/public.ts` and may be
overridden with `VITE_*` variables in a local `.env` file. Every `VITE_*` value
is compiled into public browser assets. Use only public URLs and metadata there;
never put Payonify credentials, Worker secrets, or R2 upload keys in the
frontend. Optional donation links and receive addresses are disabled when their
public destination is empty.

The default production endpoints are:

- Portal: `https://captionary.co.zw`
- Worker API: `https://api.captionary.co.zw`
- Public models and APK releases: `https://models.captionary.co.zw`

See [`.env.example`](.env.example) for the available public settings.

## Development

```powershell
npm ci
npm run dev
npm run lint
npm test
npm run build
```

`npm run build` type-checks the project and builds the static site into `dist/`.
`npm run preview` serves that production build locally.

## Deployment

The production host is Cloudflare Pages, not static assets on a Worker.
`.github/workflows/react.yml` builds the Vite app and deploys `dist/` to the
`captionary` Pages project. Preserve the SPA fallback in `public/_redirects`
when adding routes or changing hosting.

## Stack

- React 19 and React Router
- TypeScript and Vite
- Tailwind CSS 4
- Lexend and Material Symbols fonts
- Vitest and Testing Library

## License

Captionary is licensed under the GNU Affero General Public License v3.0
(AGPL-3.0). See [../LICENSE](../LICENSE).
