# Cloudflare

The site in `docs/` is served at spill.entropinia.com by the Worker `spill` (static files only). GitHub Pages publishes
the same folder from `main` as a fallback.

- `stage.sh` copies `docs/` into `.cf-site/`, plus `_headers`.
- `.github/workflows/cloudflare.yml` deploys on every push to `main` that touches `docs/` or `cloudflare/`, once the repo
  secret `CLOUDFLARE_API_TOKEN` is set. By hand: `cloudflare/stage.sh && npx wrangler@4 deploy --config cloudflare/wrangler.jsonc`.
