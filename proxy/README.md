# Eureka Synthesis Proxy

Cloudflare Worker that sits between the Eureka iOS app and the Anthropic API.
The app sends synthesis requests here; the Worker attaches the API key and
forwards the request to Anthropic. The key never touches the device.

## Setup (one-time)

1. Create a free Cloudflare account at https://dash.cloudflare.com/sign-up
2. Install dependencies:
   ```bash
   cd proxy
   npm install
   ```
3. Log in to Cloudflare from the terminal:
   ```bash
   npx wrangler login
   ```
4. Add your Anthropic API key as a secret (it will prompt you to paste the key):
   ```bash
   npx wrangler secret put ANTHROPIC_API_KEY
   ```
5. Deploy:
   ```bash
   npm run deploy
   ```
6. Wrangler will print your Worker URL. It looks like:
   `https://eureka-proxy.<your-subdomain>.workers.dev`

Copy that URL and paste it into `Eureka/Services/ApiConfig.swift` as the
`proxyBaseURL` value.

## Local development

```bash
npm run dev
```

This starts a local server (usually `http://localhost:8787`). Useful for
testing before deploying.
