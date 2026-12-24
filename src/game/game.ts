import * as THREE from 'three'
import type { AudioEngine, Sfx } from '../engine/audio'
import type { Input } from '../engine/input'
import type { Renderer } from '../engine/renderer'
import type { SaveStore } from '../engine/save'
import { HuntCamera } from './camera'
import { Environment } from './environment'
import { envTexture, bakedGeometry } from './envAssets'
import { Fx } from './fx'
import { Hunter, type HunterIntent } from './hunter'
import { BLADE } from './hunterModel'
import { heightAt, WORLD } from './terrain'

export type GameMode = 'title' | 'playing' | 'paused' | 'ended'
export type AbilityId = 'blade' | 'cable' | 'stasis' | 'kinetic'

export type ArenaHud = {
  hp: number
  maxHp: number
  stamina: number
  maxStamina: number
  wave: number
  totalWaves: number
  alive: number
  total: number
  score: number
  combo: number
  target: string
  selected: AbilityId
  cooldowns: Record<AbilityId, number>
  objective: string
  banner?: { title: string; sub: string; tone: 'teal' | 'amber' | 'coral' }
}

export type ResultSummary = {
  won: boolean
  wave: number
  score: number
  time: number
  defeated: number
  peakCombo: number
}

export type GameHooks = {
  mode(mode: GameMode): void
  toast(text: string): void
  banner(title: string, sub: string, tone?: 'teal' | 'amber' | 'coral'): void
  hurt(): void
  results(summary: ResultSummary): void
}

type MonsterKind = 'mossback' | 'ashwing' | 'tidehorn'

type MonsterSpec = {
  kind: MonsterKind
  name: string
  texture: string
  color: string
  targetHeight: number
  speed: number
}

const SPECS: MonsterSpec[] = [
  { kind: 'mossback', name: 'Mossling', texture: 'tex.hide_moss', color: '#91d36a', targetHeight: 0.76, speed: 1.45 },
  { kind: 'ashwing', name: 'Cinderbit', texture: 'tex.hide_ash', color: '#ff9a6c', targetHeight: 0.66, speed: 1.72 },
  { kind: 'tidehorn', name: 'Tidebit', texture: 'tex.hide_tide', color: '#7bd8de', targetHeight: 0.9, speed: 1.22 },
]

const _v = new THREE.Vector3()
const _v2 = new THREE.Vector3()
const _forward = new THREE.Vector3()
const _bladeBase = new THREE.Vector3()
const _bladeTip = new THREE.Vector3()
const _mid = new THREE.Vector3()
const _ab = new THREE.Vector3()
const _ap = new THREE.Vector3()

/** Shortest distance from `p` to segment `a`–`b`. */
function distPointToSegment(p: THREE.Vector3, a: THREE.Vector3, b: THREE.Vector3): number {
  _ab.subVectors(b, a)
  const lenSq = _ab.lengthSq()
  if (lenSq < 1e-8) return p.distanceTo(a)
  const t = Math.max(0, Math.min(1, _ap.copy(p).sub(a).dot(_ab) / lenSq))
  _ap.copy(a).addScaledVector(_ab, t)
  return p.distanceTo(_ap)
}

function safeSfx(audio: AudioEngine, name: Sfx, opts?: { volume?: number; pitch?: number }): void {
  try { audio.play(name, opts) } catch { /* optional supplied cue */ }
}

class ArenaMonster {
  readonly root = new THREE.Group()
  readonly pos = new THREE.Vector3()
  readonly velocity = new THREE.Vector3()
  readonly spec: MonsterSpec
  readonly maxHp: number
  hp: number
  state: 'free' | 'stasis' | 'held' | 'tethered' | 'dead' = 'free'
  stateT = 0
  attackCooldown = 1.4
  private readonly core: THREE.Mesh
  private readonly stasisRing: THREE.Mesh
  private readonly heldRing: THREE.Mesh
  private readonly body: THREE.Object3D
  private readonly eyeMaterial: THREE.MeshStandardMaterial
  private bob = Math.random() * Math.PI * 2
  private phase = Math.random() * Math.PI * 2

  constructor(spec: MonsterSpec, index: number) {
    this.spec = spec
    this.maxHp = 62 + index * 4
    this.hp = this.maxHp
    this.root.name = `shardling-${index}`

    const geometry = bakedGeometry(`model.${spec.kind}`)
    const material = new THREE.MeshStandardMaterial({
      map: envTexture(spec.texture),
      color: '#ffffff',
      roughness: 0.78,
      metalness: 0.08,
      emissive: new THREE.Color(spec.color),
      emissiveIntensity: 0.11,
      envMapIntensity: 0.42,
      flatShading: true,
    })
    if (geometry) {
      this.body = new THREE.Mesh(geometry, material)
      const bounds = geometry.boundingBox ?? new THREE.Box3().setFromObject(this.body)
      const size = bounds.getSize(new THREE.Vector3())
      const scale = spec.targetHeight / Math.max(size.y, 0.1)
      this.body.scale.setScalar(scale)
      this.body.position.y = 0.01
    } else {
      const fallback = new THREE.Group()
      const shell = new THREE.Mesh(new THREE.IcosahedronGeometry(0.42, 1), material)
      shell.scale.set(1.15, 0.72, 1.35)
      shell.position.y = 0.44
      fallback.add(shell)
      for (const side of [-1, 1]) {
        for (const z of [-1, 1]) {
          const leg = new THREE.Mesh(new THREE.CapsuleGeometry(0.06, 0.34, 4, 8), material)
          leg.position.set(side * 0.24, 0.2, z * 0.2)
          leg.rotation.z = side * 0.32
          fallback.add(leg)
        }
      }
      this.body = fallback
    }
    this.body.castShadow = true
    this.body.receiveShadow = true
    this.root.add(this.body)

    this.eyeMaterial = new THREE.MeshStandardMaterial({ color: '#dffeff', emissive: '#66fff0', emissiveIntensity: 3.5, toneMapped: false })
    for (const side of [-1, 1]) {
      const eye = new THREE.Mesh(new THREE.SphereGeometry(0.045, 8, 6), this.eyeMaterial)
      eye.position.set(side * 0.12, spec.targetHeight * 0.62, 0.23)
      eye.scale.set(1, 0.7, 0.55)
      this.root.add(eye)
    }
    this.core = new THREE.Mesh(new THREE.OctahedronGeometry(0.085, 0), new THREE.MeshStandardMaterial({ color: spec.color, emissive: spec.color, emissiveIntensity: 2.2, toneMapped: false }))
    this.core.position.y = spec.targetHeight * 0.56
    this.root.add(this.core)

    this.stasisRing = new THREE.Mesh(new THREE.TorusGeometry(0.58, 0.018, 6, 32), new THREE.MeshBasicMaterial({ color: '#8eeaff', transparent: true, opacity: 0.9, toneMapped: false }))
    this.stasisRing.rotation.x = Math.PI / 2
    this.stasisRing.position.y = 0.06
    this.stasisRing.visible = false
    this.root.add(this.stasisRing)
    this.heldRing = new THREE.Mesh(new THREE.TorusGeometry(0.52, 0.012, 6, 32), new THREE.MeshBasicMaterial({ color: '#ffcf6b', transparent: true, opacity: 0.9, toneMapped: false }))
    this.heldRing.rotation.x = Math.PI / 2
    this.heldRing.position.y = spec.targetHeight * 0.55
    this.heldRing.visible = false
    this.root.add(this.heldRing)
  }

  spawn(pos: THREE.Vector3): void {
    this.pos.copy(pos)
    this.pos.y = heightAt(pos.x, pos.z)
    this.velocity.set(0, 0, 0)
    this.hp = this.maxHp
    this.state = 'free'
    this.stateT = 0
    this.attackCooldown = 0.8 + Math.random() * 1.2
    this.root.visible = true
    this.root.position.copy(this.pos)
    this.root.rotation.set(0, Math.random() * Math.PI * 2, 0)
    this.stasisRing.visible = false
    this.heldRing.visible = false
  }

  get alive(): boolean { return this.state !== 'dead' }
  get aim(): THREE.Vector3 { return _v.set(this.pos.x, this.pos.y + this.spec.targetHeight * 0.55, this.pos.z) }

  damage(amount: number): boolean {
    if (!this.alive) return false
    if (this.state === 'stasis') {
      this.state = 'free'
      this.stateT = 0
      this.stasisRing.visible = false
    }
    this.hp = Math.max(0, this.hp - amount)
    this.core.scale.setScalar(1.3)
    if (this.hp <= 0) {
      this.state = 'dead'
      this.root.visible = false
      return true
    }
    return false
  }

  applyStasis(seconds: number): void {
    if (!this.alive) return
    this.state = 'stasis'
    this.stateT = seconds
    this.velocity.set(0, 0, 0)
    this.stasisRing.visible = true
  }

  applyTether(): void {
    if (!this.alive) return
    this.state = 'tethered'
    this.stateT = 0
    this.velocity.set(0, 0, 0)
    this.attackCooldown = 2.2
  }

  releaseTether(): void {
    if (!this.alive || this.state !== 'tethered') return
    this.state = 'free'
    this.attackCooldown = 1.4
  }

  applyKinetic(seconds: number): void {
    if (!this.alive) return
    this.state = 'held'
    this.stateT = seconds
    this.velocity.set(0, 0, 0)
    this.heldRing.visible = true
  }

  releaseKinetic(dir: THREE.Vector3, force: number): void {
    if (!this.alive) return
    this.state = 'free'
    this.stateT = 0
    this.heldRing.visible = false
    this.velocity.copy(dir).multiplyScalar(force)
  }

  update(dt: number, player: THREE.Vector3, time: number, onAttack: () => void): void {
    if (!this.alive) return
    this.stateT = Math.max(0, this.stateT - dt)
    this.attackCooldown = Math.max(0, this.attackCooldown - dt)
    this.bob += dt * (this.state === 'free' ? 7 : 2)
    this.core.scale.lerp(_v2.setScalar(1 + Math.sin(this.bob) * 0.18), 0.18)
    this.root.rotation.y += dt * (this.state === 'held' ? 2.7 : 0.45)

    if (this.state === 'stasis') {
      this.stasisRing.rotation.z += dt * 2.4
      this.stasisRing.visible = true
      this.root.position.y = this.pos.y + 0.04
      if (this.stateT <= 0) {
        this.state = 'free'
        this.stasisRing.visible = false
      }
      return
    }
    if (this.state === 'held') {
      this.heldRing.rotation.z -= dt * 2.8
      this.heldRing.visible = true
      this.root.position.y = this.pos.y + 1.0 + Math.sin(this.bob * 0.8 + this.phase) * 0.12
      return
    }
    if (this.state === 'tethered') {
      this.root.position.y = this.pos.y + Math.sin(this.bob) * 0.02
      return
    }

    const toPlayer = _v.subVectors(player, this.pos)
    toPlayer.y = 0
    const distance = toPlayer.length()
    if (distance > 0.001) toPlayer.normalize()
    if (this.velocity.lengthSq() > 0.02) {
      this.pos.addScaledVector(this.velocity, dt)
      this.velocity.multiplyScalar(Math.exp(-4.8 * dt))
    } else if (distance > 2.15) {
      const strafe = Math.sin(time * 1.2 + this.phase) * 0.25
      _v2.set(-toPlayer.z * strafe, 0, toPlayer.x * strafe).add(toPlayer)
      this.pos.addScaledVector(_v2, this.spec.speed * dt)
    } else {
      const orbit = Math.sin(time * 1.7 + this.phase) > 0 ? 1 : -1
      this.pos.x += -toPlayer.z * orbit * this.spec.speed * 0.42 * dt
      this.pos.z += toPlayer.x * orbit * this.spec.speed * 0.42 * dt
      if (this.attackCooldown <= 0) {
        this.attackCooldown = 2.1 + Math.random() * 1.3
        onAttack()
      }
    }
    const r = Math.hypot(this.pos.x, this.pos.z)
    if (r > WORLD.arena * 0.78) this.pos.multiplyScalar((WORLD.arena * 0.78) / r)
    this.pos.y = heightAt(this.pos.x, this.pos.z)
    this.root.position.copy(this.pos)
    this.root.position.y += Math.sin(this.bob) * 0.025
    if (distance > 0.01) this.root.lookAt(player.x, this.root.position.y, player.z)
  }
}

export class Game {
  readonly scene = new THREE.Scene()
  readonly cam = new HuntCamera()
  readonly env: Environment
  readonly fx: Fx
  readonly hunter = new Hunter()
  mode: GameMode = 'title'
  tuning?: { activate(boundary: 'run' | 'dodge'): void; readonly unranked: boolean }

  private readonly monsters: ArenaMonster[] = []
  private readonly arenaCenter = new THREE.Vector3(0, 0, -8)
  private readonly cable = new THREE.Line(new THREE.BufferGeometry(), new THREE.LineBasicMaterial({ color: '#70f6ff', transparent: true, opacity: 0.92, linewidth: 2, toneMapped: false }))
  private readonly arenaRings: THREE.Mesh[] = []
  private wave = 0
  private readonly totalWaves = 3
  private waveDelay = 0
  private runTime = 0
  private score = 0
  private kills = 0
  private combo = 0
  private comboTimer = 0
  private peakCombo = 0
  private targetIndex = -1
  private cableTarget: ArenaMonster | null = null
  private kineticTarget: ArenaMonster | null = null
  private hurtGrace = 0
  private selected: AbilityId = 'blade'
  private cooldowns: Record<AbilityId, number> = { blade: 0, cable: 0, stasis: 0, kinetic: 0 }
  private banner: ArenaHud['banner']
  private ended = false
  private readonly startPos = new THREE.Vector3(0, 0, 12)

  constructor(
    private readonly renderer: Renderer,
    private readonly input: Input,
    private readonly audio: AudioEngine,
    private readonly save: SaveStore,
    private readonly hooks: GameHooks,
    envHdr: THREE.DataTexture | null,
  ) {
    this.env = new Environment(this.scene, save.settings.quality)
    this.fx = new Fx(this.scene)
    this.fx.density = save.settings.quality === 'low' ? 0.45 : save.settings.quality === 'medium' ? 0.75 : 1
    this.scene.add(this.hunter.model.root, this.cable)
    this.cable.visible = false
    if (envHdr) {
      const pmrem = new THREE.PMREMGenerator(renderer.gl)
      envHdr.mapping = THREE.EquirectangularReflectionMapping
      this.scene.environment = pmrem.fromEquirectangular(envHdr).texture
      this.scene.environmentIntensity = 0.28
      pmrem.dispose()
    }
    this.buildArenaMarkers()
    this.hunter.reset(this.startPos, Math.PI)
    this.hunter.model.root.visible = true
    this.cam.snap(this.hunter.pos, Math.PI, 0.2)
  }

  setQuality(q: 'low' | 'medium' | 'high'): void {
    this.env.setQuality(q)
    this.renderer.applyQuality(q)
    this.fx.density = q === 'low' ? 0.45 : q === 'medium' ? 0.75 : 1
  }

  start(): void {
    this.tuning?.activate('run')
    this.wave = 0
    this.score = 0
    this.kills = 0
    this.combo = 0
    this.comboTimer = 0
    this.peakCombo = 0
    this.runTime = 0
    this.ended = false
    this.selected = 'blade'
    this.cooldowns = { blade: 0, cable: 0, stasis: 0, kinetic: 0 }
    this.fx.clearAll()
    this.cable.visible = false
    this.cableTarget = null
    this.kineticTarget = null
    this.hunter.reset(this.startPos, Math.PI)
    this.hunter.model.root.visible = true
    this.cam.snap(this.hunter.pos, Math.PI, 0.2)
    this.spawnWave(1)
    this.setMode('playing')
    this.input.gameplay = true
    this.input.lockPointer()
    safeSfx(this.audio, 'banner')
    this.showBanner('SHARDBOUND ONLINE', 'Three waves. Four powers. No single right answer.', 'teal')
  }

  pause(): void {
    if (this.mode !== 'playing') return
    this.setMode('paused')
    this.input.gameplay = false
    this.input.unlockPointer()
  }

  resume(): void {
    if (this.mode !== 'paused') return
    this.input.clearPresses()
    this.setMode('playing')
    this.input.gameplay = true
    this.input.lockPointer()
  }

  toTitle(): void {
    this.input.unlockPointer()
    this.input.gameplay = false
    this.setMode('title')
    this.hunter.model.root.visible = true
  }

  private setMode(mode: GameMode): void {
    this.mode = mode
    this.audio.setPaused(mode === 'paused')
    this.hooks.mode(mode)
  }

  private buildArenaMarkers(): void {
    const markerMat = new THREE.MeshBasicMaterial({ color: '#24d7d0', transparent: true, opacity: 0.2, toneMapped: false })
    for (const radius of [10, 18, 28]) {
      const ring = new THREE.Mesh(new THREE.TorusGeometry(radius, 0.018, 6, 96), markerMat.clone())
      ring.rotation.x = Math.PI / 2
      ring.position.set(this.arenaCenter.x, heightAt(this.arenaCenter.x, this.arenaCenter.z) + 0.04, this.arenaCenter.z)
      this.scene.add(ring)
      this.arenaRings.push(ring)
    }
  }

  private spawnWave(wave: number): void {
    this.wave = wave
    for (const m of this.monsters) this.scene.remove(m.root)
    this.monsters.length = 0
    const count = 2 + wave * 2
    for (let i = 0; i < count; i += 1) {
      const spec = SPECS[(i + wave) % SPECS.length]
      const m = new ArenaMonster(spec, i + wave * 10)
      const a = (i / count) * Math.PI * 2 + wave * 0.7
      const radius = 13 + (i % 3) * 4 + wave
      m.spawn(new THREE.Vector3(this.arenaCenter.x + Math.cos(a) * radius, 0, this.arenaCenter.z + Math.sin(a) * radius))
      this.monsters.push(m)
      this.scene.add(m.root)
    }
    this.waveDelay = 0
    this.showBanner(`WAVE ${wave} / ${this.totalWaves}`, `${count} shardlings entering the basin`, 'amber')
  }

  private showBanner(title: string, sub: string, tone: 'teal' | 'amber' | 'coral' = 'teal'): void {
    this.banner = { title, sub, tone }
    this.hooks.banner(title, sub, tone)
  }

  private get alive(): ArenaMonster[] {
    return this.monsters.filter(m => m.alive)
  }

  private target(): ArenaMonster | null {
    if (this.targetIndex >= 0 && this.monsters[this.targetIndex]?.alive) return this.monsters[this.targetIndex]
    return this.pickTarget()
  }

  private pickTarget(): ArenaMonster | null {
    const camera = this.cam.camera
    camera.getWorldDirection(_forward)
    let best: ArenaMonster | null = null
    let bestScore = -Infinity
    for (const m of this.monsters) {
      if (!m.alive) continue
      const to = _v.subVectors(m.aim, camera.position)
      const distance = to.length()
      if (distance > 24) continue
      const score = to.normalize().dot(_forward) * 2 - distance * 0.025
      if (score > bestScore) { bestScore = score; best = m }
    }
    return best
  }

  private useCable(): void {
    if (this.cooldowns.cable > 0) return
    const target = this.target()
    if (!target) { this.hooks.toast('No shardling in tether range'); return }
    this.cableTarget = target
    this.cooldowns.cable = 2.4
    target.applyTether()
    this.score += 20
    safeSfx(this.audio, 'grapple')
    this.showBanner('TETHER LOCK', 'Cable attached · pull them into your lightsaber range', 'teal')
  }

  private useStasis(): void {
    if (this.cooldowns.stasis > 0) return
    const target = this.target()
    if (!target) { this.hooks.toast('Aim at a shardling to freeze it'); return }
    target.applyStasis(2.8)
    this.cooldowns.stasis = 5.8
    this.fx.ring(target.aim, 1.6, '#8eeaff', 0.75)
    this.fx.sparks(target.aim, 22, '#8eeaff', 8)
    safeSfx(this.audio, 'charge', { pitch: 1.35 })
    this.showBanner('STASIS FIELD', 'Frozen targets take a clean lightsaber hit', 'teal')
  }

  private useKinetic(): void {
    if (this.cooldowns.kinetic > 0) return
    const target = this.kineticTarget ?? this.target()
    if (!target) { this.hooks.toast('No target for telekinesis'); return }
    target.applyKinetic(0.85)
    this.kineticTarget = target
    this.cooldowns.kinetic = 4.6
    this.score += 30
    this.fx.ring(target.aim, 1.25, '#ffcf6b', 0.7)
    safeSfx(this.audio, 'whoosh', { pitch: 1.2 })
    this.showBanner('KINETIC GRIP', 'Hold the shardling, then fling it through the pack', 'amber')
  }

  private updateAbility(dt: number): void {
    for (const key of Object.keys(this.cooldowns) as AbilityId[]) this.cooldowns[key] = Math.max(0, this.cooldowns[key] - dt)
    if (this.input.pressed('grapple')) this.useCable()
    if (this.input.pressed('potion')) this.useStasis()
    if (this.input.pressed('interact')) this.useKinetic()
    if (this.input.pressed('lockon')) {
      const current = this.target()
      const idx = current ? this.monsters.indexOf(current) : -1
      const next = this.monsters.findIndex((m, i) => m.alive && i > idx)
      this.targetIndex = next >= 0 ? next : this.monsters.findIndex(m => m.alive)
    }
    if (this.input.pressed('dodge')) this.selected = 'blade'
  }

  private updateCable(dt: number): void {
    const target = this.cableTarget
    if (!target || !target.alive || this.cooldowns.cable <= 1.2) {
      if (target?.alive && target.state === 'tethered') target.releaseTether()
      if (this.cooldowns.cable <= 1.2) this.cableTarget = null
      this.cable.visible = false
      return
    }
    const from = this.hunter.model.launcher.getWorldPosition(_v)
    this.cam.camera.getWorldDirection(_forward).setY(0).normalize()
    _v2.copy(this.hunter.pos).addScaledVector(_forward, 2.05)
    target.pos.lerp(_v2, 1 - Math.exp(-5.5 * dt))
    target.pos.y = heightAt(target.pos.x, target.pos.z)
    target.root.position.copy(target.pos)
    const to = target.aim
    const arr = this.cable.geometry.getAttribute('position') as THREE.BufferAttribute | undefined
    if (!arr || arr.count !== 2) {
      this.cable.geometry.dispose()
      this.cable.geometry = new THREE.BufferGeometry().setFromPoints([from, to])
    } else {
      arr.setXYZ(0, from.x, from.y, from.z)
      arr.setXYZ(1, to.x, to.y, to.z)
      arr.needsUpdate = true
    }
    this.cable.visible = true
    this.fx.wisp(to, new THREE.Vector3(0, 0.5, 0), 0.9)
  }

  private updateKinetic(dt: number): void {
    const target = this.kineticTarget
    if (!target || !target.alive) { this.kineticTarget = null; return }
    if (target.state === 'held') {
      const forward = this.cam.camera.getWorldDirection(_forward).setY(0).normalize()
      target.pos.lerp(this.hunter.pos, 1 - Math.exp(-2 * dt))
      target.pos.addScaledVector(forward, 2.3)
      target.root.position.copy(target.pos)
      if (target.stateT <= 0.02) {
        target.releaseKinetic(forward, 8.5)
        const killed = target.damage(28)
        this.fx.shockwave(target.aim, 1.4, '#ffcf6b')
        this.onMonsterHit(target, 28, killed, '#ffcf6b')
        this.kineticTarget = null
      }
    }
  }

  private resolveBlade(): void {
    const swing = this.hunter.activeSwing
    if (!swing) return
    this.hunter.bladeSegment(_bladeBase, _bladeTip)
    _mid.lerpVectors(_bladeBase, _bladeTip, 0.5)
    const heavy = swing.heavy || swing.level > 0
    const damage = heavy ? 52 + swing.level * 14 : 28
    const reach = BLADE.radius + (heavy ? 0.55 : 0.42)
    let hits = 0
    for (const target of this.monsters) {
      if (!target.alive) continue
      const dist = distPointToSegment(target.aim, _bladeBase, _bladeTip)
      if (dist > reach + target.spec.targetHeight * 0.35) continue
      const killed = target.damage(damage)
      this.onMonsterHit(target, damage, killed, heavy ? '#ffbf66' : '#7ff8ff')
      hits += 1
      swing.hit = true
      break
    }
    if (hits > 0) {
      safeSfx(this.audio, heavy ? 'trueSlash' : 'hit', { pitch: heavy ? 0.85 : 1.15 })
      this.fx.trailStart(heavy ? '#ffb35a' : '#63f6ff')
      this.fx.trailPush(_bladeBase, _bladeTip)
      this.fx.flash(_mid, heavy ? '#ffbf66' : '#7ff8ff', heavy ? 3.6 : 2.2, 'arc')
    }
  }

  private onMonsterHit(target: ArenaMonster, damage: number, killed: boolean, color: string): void {
    this.score += Math.round(damage * (this.combo > 0 ? 1 + Math.min(1.5, this.combo * 0.08) : 1))
    this.combo += 1
    this.comboTimer = 2.4
    this.peakCombo = Math.max(this.peakCombo, this.combo)
    this.fx.impact(target.aim, color, damage > 40, target.state === 'stasis')
    if (killed) {
      this.kills += 1
      this.score += 90
      this.fx.debrisBurst(target.aim, 8, 4)
      safeSfx(this.audio, 'break', { pitch: 1.1 })
      this.hooks.toast(`${target.spec.name} dispersed · +${90 + Math.round(damage)}`)
    }
  }

  private cablePulling(): boolean {
    const target = this.cableTarget
    return !!(target?.alive && target.state === 'tethered' && this.cooldowns.cable > 1.2)
  }

  private hurtPlayer(from: THREE.Vector3): void {
    if (this.hurtGrace > 0 || this.hunter.iframes || this.hunter.meleeTrading || this.cablePulling() || this.mode !== 'playing') return
    const result = this.hunter.applyHit(12, 'back', from)
    if (result === 'hit') {
      this.hurtGrace = 0.5
      this.hooks.hurt()
      safeSfx(this.audio, 'hurt')
      this.fx.flash(this.hunter.pos, '#ff5572', 2.5, 'star')
      if (this.hunter.vitals.hp <= 0) this.end(false)
    }
  }

  private end(won: boolean): void {
    if (this.ended) return
    this.ended = true
    this.input.gameplay = false
    this.input.unlockPointer()
    this.mode = 'ended'
    this.hunter.victory()
    this.hooks.mode('ended')
    if (won) {
      safeSfx(this.audio, 'victory')
      this.audio.stinger('victory', 4)
      this.showBanner('ARENA CLEARED', 'Every shard dispersed. Try a different power route.', 'teal')
    } else {
      safeSfx(this.audio, 'fail')
      this.showBanner('SIGNAL LOST', 'The swarm overwhelmed the suit. Reconfigure and try again.', 'coral')
    }
    this.hooks.results({ won, wave: this.wave, score: this.score, time: this.runTime, defeated: this.kills, peakCombo: this.peakCombo })
  }

  step(dt: number): void {
    if (this.mode !== 'playing') return
    this.runTime += dt
    this.hurtGrace = Math.max(0, this.hurtGrace - dt)
    this.comboTimer = Math.max(0, this.comboTimer - dt)
    if (this.comboTimer <= 0) this.combo = 0
    this.updateAbility(dt)
    const move = this.input.move()
    const intent: HunterIntent = {
      moveX: move.x,
      moveY: move.y,
      camYaw: this.cam.yaw,
      sprint: this.input.held('sprint'),
      attack: this.input.pressed('attack'),
      heavyHeld: this.input.held('heavy'),
      heavy: this.input.pressed('heavy'),
      dodge: this.input.pressed('dodge'),
      grapple: false,
      potion: false,
    }
    this.hunter.update(dt, intent, { anchors: [], grappleTarget: -1, bucking: false, monsterAlive: false, pushSpheres: [] })
    this.resolveBlade()
    if (this.hunter.inSwingWindow) this.fx.trailPush(_bladeBase, _bladeTip)
    else this.fx.trailEnd()

    const player = this.hunter.pos
    for (const m of this.monsters) {
      m.update(dt, player, this.runTime, () => this.hurtPlayer(m.aim))
      if (m.state === 'free' && m.pos.distanceTo(player) < 0.95 && !this.hunter.meleeTrading) this.hurtPlayer(m.aim)
    }
    this.updateCable(dt)
    this.updateKinetic(dt)
    this.env.setTramplers(this.alive.slice(0, 8).map(m => ({ x: m.pos.x, y: m.pos.y, z: m.pos.z, r: 0.8 })))

    if (this.alive.length === 0) {
      if (this.waveDelay <= 0) this.waveDelay = 2.2
      else {
        this.waveDelay -= dt
        if (this.waveDelay <= 0) {
          if (this.wave < this.totalWaves) this.spawnWave(this.wave + 1)
          else this.end(true)
        }
      }
    }
  }

  frame(frameSeconds: number): void {
    const dt = Math.min(frameSeconds, 0.05)
    const focus = this.hunter.pos
    if (this.mode === 'title') {
      this.cam.orbit(dt, this.arenaCenter, 20, 7.4, 0.08, 4.4)
    } else {
      const look = this.input.consumeLook(dt)
      const target = this.target()
      this.cam.update(dt, {
        target: focus,
        look,
        sensitivity: this.save.settings.sensitivity,
        invertY: this.save.settings.invertY,
        lockTarget: target?.aim ?? null,
        mounted: false,
        riding: false,
        sprinting: this.hunter.sprinting,
        charge: this.hunter.chargeProgress,
        monsterDistance: target ? target.pos.distanceTo(focus) : 20,
        monsterHeight: target?.spec.targetHeight ?? 1,
        shakeEnabled: this.save.settings.shake,
      })
    }
    const menu = this.mode !== 'playing'
    const env = this.env.update(dt, this.cam.camera, focus, { lite: menu })
    if (!menu && env.embers) this.fx.embers(env.embers, 2, '#ffb35a', 0.5, 1.6)
    if (menu) this.fx.trailEnd()
    this.fx.update(menu ? dt * 0.35 : dt)
    this.renderer.render(this.scene, this.cam.camera)
  }

  hud(): ArenaHud {
    const alive = this.alive.length
    const target = this.target()
    const objective = this.mode === 'title' ? 'Enter the basin and test your loadout' : alive > 0 ? `Disperse ${alive} shardlings` : this.wave < this.totalWaves ? 'Wave clear · recalibrating' : 'Final wave clear · extraction ready'
    return {
      hp: this.hunter.vitals.hp,
      maxHp: this.hunter.vitals.max,
      stamina: this.hunter.vitals.stamina,
      maxStamina: this.hunter.vitals.maxStamina,
      wave: this.wave,
      totalWaves: this.totalWaves,
      alive,
      total: this.monsters.length,
      score: this.score,
      combo: this.combo,
      target: target ? target.spec.name : 'NO LOCK',
      selected: this.selected,
      cooldowns: { ...this.cooldowns },
      objective,
      banner: this.banner,
    }
  }
}
