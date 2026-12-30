'use client'

import { Carousel } from './carousel'
import { usePlayer } from './player-frame'
import { featured } from './skins'
import { themes } from './themes'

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
