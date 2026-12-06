import fs from 'node:fs'
import path from 'node:path'
import { defineConfig } from 'vitepress'

function getLstripVersion(): string {
  const mainLuauPath = path.resolve(import.meta.dirname, '../../src/main.luau')
  const content = fs.readFileSync(mainLuauPath, 'utf-8')
  const match = content.match(/local\s+VERSION\s*=\s*"([^"]+)"/)
  return match ? match[1] : 'X.X.X'
}

const lstripVersion = getLstripVersion()

// https://vitepress.dev/reference/site-config
export default defineConfig({
  title: 'lstrip',
  description: 'A CLI tool with flexible options for removing comments from Luau code.',
  base: '/lstrip/',
  markdown: {
    config(md) {
      const replaceVersion = (str: string) => str.replaceAll('vX.X.X', `v${lstripVersion}`)

      md.core.ruler.push('replace-lstrip-version', (state) => {
        for (const token of state.tokens) {
          if (token.content) {
            token.content = replaceVersion(token.content)
          }
          if (token.children) {
            for (const child of token.children) {
              if (child.content) {
                child.content = replaceVersion(child.content)
              }
            }
          }
        }
      })
    },
  },
  themeConfig: {
    search: {
      provider: 'local',
    },

    nav: [
      { text: 'Getting Started', link: '/getting-started' },
      { text: 'CLI', link: '/commands' },
      { text: 'Config', link: '/configuration' },
    ],

    sidebar: [
      {
        text: 'Documentation',
        items: [
          { text: 'Getting Started', link: '/getting-started' },
          { text: 'CLI Commands & Flags', link: '/commands' },
          { text: 'Configuration (TOML)', link: '/configuration' },
        ],
      },
    ],

    socialLinks: [
      { icon: 'github', link: 'https://github.com/0a-r4/lstrip' },
    ],
  },
})

