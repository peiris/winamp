const host = process.env.NODE_ENV === 'production' ? 'https://assets.winampformac.com' : ''

export const asset = (path: string) => host + path
