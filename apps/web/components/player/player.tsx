'use client'

import { usePlayer } from '@/hooks/use-player'
import { featured } from '@/lib/skins'
import { themes } from '@/lib/themes'
import { Carousel } from './carousel'

function requested() {
  const id = new URLSearchParams(location.search).get('theme')
  const theme = themes.find(theme => theme.id === id)
  return featured.find(skin => skin.name === theme?.name)
}

export function Player() {
  const { player, current, pending, wear, warm, prepare } = usePlayer(requested, { greets: true })
  return (
    <>
      <Carousel current={current} pending={pending} onPick={wear} onSee={warm} onNear={prepare} />
      {player}
    </>
  )
}
