export interface Codecs {
  HEAPU8: Uint8Array<ArrayBuffer>
  HEAPF32: Float32Array<ArrayBuffer>
  HEAPF64: Float64Array<ArrayBuffer>
  FS: {
    mkdir(path: string): void
    mount(type: unknown, options: { blobs: { name: string; data: Blob }[] }, path: string): void
  }
  WORKERFS: unknown
  _malloc(size: number): number
  _free(address: number): void
  _web_results(): number
  _web_problem(): number
  _web_open(path: number, song: number, pictures: boolean): number
  _web_tag(index: number, value: boolean): number
  _web_cover(): number
  _web_song_length(song: number): number
  _web_sound(channel: number): number
  _web_read(count: number): number
  _web_seek(time: number): number
  _web_picture(until: number): number
  _web_pixels(): number
  _web_opus(data: number, size: number, count: number): number
}

export default function (options: {
  instantiateWasm(
    imports: WebAssembly.Imports, done: (instance: WebAssembly.Instance, module: WebAssembly.Module) => void,
  ): void
}): Promise<Codecs>

declare global {
  class FileReaderSync {
    readAsArrayBuffer(blob: Blob): ArrayBuffer
    readAsText(blob: Blob): string
  }
}
