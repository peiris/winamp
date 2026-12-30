const sound = [
  'mp3', 'mp2', 'mp1', 'm4a', 'aac', 'alac', 'flac', 'wav', 'aif', 'aiff', 'aifc', 'caf', 'au', 'snd', 'ogg',
  'oga', 'opus', 'wma', 'ape', 'wv', 'tta', 'ac3', 'dts', 'mka', 'amr', 'dsf', 'dff',
]
const modules = [
  'mod', 'xm', 's3m', 'it', 'mptm', 'mtm', '669', 'stm', 'ult', 'med', 'okt', 'far', 'amf', 'dmf', 'psm', 'umx',
]
export const games = ['nsf', 'nsfe', 'spc', 'gbs', 'vgm', 'vgz', 'gym', 'hes', 'kss', 'ay', 'sap']
export const midi = ['mid', 'midi', 'rmi', 'kar']
const movies = [
  'nsv', 'mp4', 'm4v', 'mov', 'mkv', 'webm', 'avi', 'wmv', 'asf', 'flv', 'mpg', 'mpeg', 'vob', 'ts', 'm2ts',
  'mts', '3gp', 'ogv',
]
export const playable = new Set([...sound, ...modules, ...games, ...midi, ...movies])

export const extension = (name: string) => /\.([a-z0-9]{1,5})$/i.exec(name)?.[1].toLowerCase() ?? ''
