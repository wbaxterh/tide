// @ts-check
import { themes as prismThemes } from 'prism-react-renderer';

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: 'Tide',
  tagline: 'Agent-first mobile apps in MoonBit',
  favicon: 'img/favicon.svg',

  url: 'https://wbaxterh.github.io',
  baseUrl: '/tide/',
  organizationName: 'wbaxterh',
  projectName: 'tide',
  trailingSlash: false,

  onBrokenLinks: 'throw',

  // Only the cascade-layers flag is on. PokeDocs injects the brand colours
  // ahead of the CSS bundle, and they only win when the bundle is layered.
  // The blanket `v4: true` flag stays off: it breaks ::: admonitions in .md.
  future: {
    v4: {
      useCssCascadeLayers: true,
    },
  },

  // `markdown.mermaid` and `@docusaurus/theme-mermaid` stay off. PokeDocs
  // renders mermaid fences to inline SVG at build time.

  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  presets: [
    [
      '@pokedocs/preset',
      /** @type {import('@pokedocs/preset').PokedocsPresetOptions} */
      ({
        branding: {
          brandColor: { light: '#A82E20', dark: '#FF806B' },
          logo: 'img/logo.svg',
          favicon: 'img/favicon.svg',
          colorMode: 'dark',
        },
        docs: {
          sidebarPath: './sidebars.js',
          routeBasePath: '/',
          editUrl: 'https://github.com/wbaxterh/tide/tree/main/website/',
        },
        theme: {
          customCss: './src/css/custom.css',
        },
      }),
    ],
  ],

  themeConfig:
    /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      colorMode: {
        defaultMode: 'dark',
        respectPrefersColorScheme: true,
      },
      navbar: {
        title: 'Tide',
        logo: {
          alt: 'Tide logo',
          src: 'img/logo.svg',
          srcDark: 'img/logo-night.svg',
        },
        items: [
          {
            type: 'docSidebar',
            sidebarId: 'docs',
            position: 'left',
            label: 'Docs',
          },
          {
            href: 'https://github.com/wbaxterh/tide',
            label: 'GitHub',
            position: 'right',
          },
        ],
      },
      footer: {
        style: 'dark',
        copyright: 'Tide is Apache-2.0 licensed.',
      },
      prism: {
        theme: prismThemes.github,
        darkTheme: prismThemes.dracula,
        additionalLanguages: ['bash'],
      },
    }),
};

export default config;
