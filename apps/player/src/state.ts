import type { App } from './app'

export let app: App
export const startWidth = 425

export function setApp(next: App) {
  app = next
}
