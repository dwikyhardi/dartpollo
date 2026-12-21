import { defineConfig } from 'astro/config';

export default defineConfig({
  site: 'https://dwikyhardi.github.io',
  base: '/dartpollo',
  // The content security policy in DocsLayout blocks inline scripts, so
  // scripts stay separate files and the toolbar of `astro dev` is off.
  vite: { build: { assetsInlineLimit: 0 } },
  devToolbar: { enabled: false },
});
