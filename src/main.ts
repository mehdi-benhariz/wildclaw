import './styles/main.css'
import './styles/hud.css'
import { Assets } from './engine/assets'
import { AudioEngine } from './engine/audio'
import { Input } from './engine/input'
import { GameLoop } from './engine/loop'
import { Renderer, suggestQuality } from './engine/renderer'
import { SaveStore } from './engine/save'
import { Game } from './game/game'
import { setEnvSource } from './game/envAssets'
import { setHunterSource } from './game/hunterModel'
import { MANIFEST, MUSIC } from './game/manifest'
import { setMonsterTextureSource } from './game/monsters/rig'
import { setMonsterModelSource } from './game/monsters/meshRig'
import { TouchControls } from './ui/touch'
import { Ui } from './ui/ui'

function safeStorage(): Storage | null {
  try {
    const storage = window.localStorage
    storage.getItem('probe')
    return storage
  } catch { return null }
}

async function boot(): Promise<void> {
  const canvas = document.querySelector<HTMLCanvasElement>('#game')!
  const root = document.querySelector<HTMLElement>('#ui')!
  const bootEl = document.querySelector<HTMLElement>('#boot')
  const save = new SaveStore(safeStorage(), suggestQuality())
  const input = new Input(canvas)
  const audio = new AudioEngine()
  audio.setVolumes(save.settings.music, save.settings.sfx, save.settings.muted)
  let renderer: Renderer
  try { renderer = new Renderer(canvas, save.settings.quality) } catch (error) {
    console.error(error)
    if (bootEl) bootEl.querySelector('.boot-text')!.textContent = 'Renderer unavailable.'
    return
  }

  const assets = new Assets(MANIFEST, import.meta.env.BASE_URL)
  const Offline = window.OfflineAudioContext ?? (window as unknown as { webkitOfflineAudioContext?: typeof OfflineAudioContext }).webkitOfflineAudioContext
  if (Offline) {
    const decoder = new Offline(2, 44100, 44100)
    assets.decodeAudio = data => decoder.decodeAudioData(data)
  }
  audio.buffers = name => assets.buffer(`sfx.${name}`)
  const base = import.meta.env.BASE_URL
  audio.setMusic({ explore: base + MUSIC.explore, battle: base + MUSIC.battle, enraged: base + MUSIC.enraged, victory: base + MUSIC.victory })
  const fill = bootEl?.querySelector<HTMLElement>('.boot-fill')
  const pct = bootEl?.querySelector<HTMLElement>('.boot-pct')
  assets.onProgress(name => {
    if (name === 'boot') {
      const progress = assets.progressOf(['boot'])
      if (fill) fill.style.transform = `scaleX(${progress.toFixed(3)})`
      if (pct) pct.textContent = `${Math.round(progress * 100)}%`
    }
  })
  await assets.bundle('boot').catch(error => console.warn('boot assets', error))
  setHunterSource({ gltf: key => assets.maybeGltf(key), texture: key => assets.texture(key) })
  setMonsterTextureSource(key => assets.texture(key))
  setMonsterModelSource(key => assets.maybeGltf(key))
  setEnvSource({ texture: key => assets.texture(key), gltf: key => assets.maybeGltf(key) })
  await assets.bundle('hunt', 'next').catch(error => console.warn('hunt assets', error))
  assets.concurrency = save.settings.quality === 'low' ? 2 : 3
  if (save.settings.quality !== 'low') {
    void assets.bundle('stage:ashwing', 'background')
    void assets.bundle('stage:tidehorn', 'background')
  }
  if (bootEl) bootEl.classList.add('done')
  window.setTimeout(() => bootEl?.remove(), 600)

  let game: Game
  let loop: GameLoop
  const ui = new Ui(root, audio)
  ui.onStart = () => { audio.unlock(); game.start(); loop.resetAccumulator() }
  ui.onResume = () => { game.resume(); loop.resetAccumulator() }
  ui.onTitle = () => game.toTitle()
  game = new Game(renderer, input, audio, save, ui.hooks, assets.hdr('env.hdr') ?? null)
  new TouchControls(root, canvas, input, () => game.mode === 'playing')
  let nextFrame = 0
  const frameBudget = () => {
    if (document.hidden) return 250
    if (game.mode === 'playing') return 1000 / 60
    return 1000 / 30
  }
  loop = new GameLoop({
    step: dt => game.step(dt),
    render: (_alpha, frameSeconds) => {
      input.update()
      const now = performance.now()
      const budget = frameBudget()
      if (now < nextFrame) return
      nextFrame = now + budget
      assets.pump()
      if (game.mode === 'playing' && frameSeconds > 1 / 40) assets.pressure(3)
      game.frame(frameSeconds)
      ui.frame(game)
    },
  })
  loop.start()
  ui.setMode('title')

  document.addEventListener('pointerlockchange', () => {
    if (!document.pointerLockElement && game.mode === 'playing' && input.device === 'keyboard') game.pause()
  })
  canvas.addEventListener('click', () => {
    if (game.mode === 'playing' && !input.pointerLocked) input.lockPointer()
  })
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) { game.pause(); audio.suspend() } else audio.resume()
  })
  window.addEventListener('keydown', event => {
    if (event.code === 'Escape' && game.mode === 'paused') game.resume()
  })
}

void boot()
