import { App } from './app'
import { connectHost } from './host'

void new App().start().then(connectHost)
