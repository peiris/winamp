import { existsSync } from 'node:fs'
import { Readable } from 'node:stream'
import { defineConfig, type Plugin } from 'vite'

const functions: Plugin = {
  name: 'functions',
  configureServer(server) {
    server.middlewares.use(async (request, reply, next) => {
      const url = new URL(request.url ?? '/', `http://localhost:${server.config.server.port}`)
      const name = /^\/api\/([a-z]+)$/.exec(url.pathname)?.[1]
      const file = `${server.config.root}/api/${name}.ts`
      if (!name || !existsSync(file)) return next()
      const stop = new AbortController()
      reply.on('close', () => stop.abort())
      try {
        const { GET } = await server.ssrLoadModule(file)
        const answer: Response = await GET(new Request(url, { signal: stop.signal }))
        reply.writeHead(answer.status, Object.fromEntries(answer.headers))
        if (!answer.body) return reply.end()
        Readable.fromWeb(answer.body as never).on('error', () => reply.destroy()).pipe(reply)
      } catch (error) {
        next(error)
      }
    })
  },
}

export default defineConfig({
  base: './',
  plugins: [functions],
  build: { assetsInlineLimit: 0, target: 'es2022' },
  server: { port: 3001 },
})
