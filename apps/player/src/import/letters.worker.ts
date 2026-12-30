import { solve, type Search, type Task } from './letters'

onmessage = ({ data: { id, search, tasks } }: MessageEvent<{ id: number; search: Search; tasks: Task[] }>) => {
  postMessage({ id, fits: solve(search, tasks) })
}
