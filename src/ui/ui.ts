import type { AudioEngine } from '../engine/audio'
import type { Game, GameHooks, GameMode, ArenaHud, ResultSummary } from '../game/game'

function fmtTime(seconds: number): string {
  const whole = Math.max(0, Math.floor(seconds))
  return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, '0')}`
}

export class Ui {
  readonly hooks: GameHooks
  onStart: () => void = () => undefined
  onResume: () => void = () => undefined
  onTitle: () => void = () => undefined
  private readonly root: HTMLElement
  private readonly title: HTMLElement
  private readonly pause: HTMLElement
  private readonly results: HTMLElement
  private readonly hud: HTMLElement
  private readonly toastEl: HTMLElement
  private readonly bannerEl: HTMLElement
  private readonly hpFill: HTMLElement
  private readonly staminaFill: HTMLElement
  private readonly waveEl: HTMLElement
  private readonly objectiveEl: HTMLElement
  private readonly aliveEl: HTMLElement
  private readonly scoreEl: HTMLElement
  private readonly comboEl: HTMLElement
  private readonly targetEl: HTMLElement
  private readonly abilityEls = new Map<string, HTMLElement>()
  private bannerTimer = 0

  constructor(root: HTMLElement, private readonly audio: AudioEngine) {
    this.root = root
    root.innerHTML = `
      <div class="screen screen-title is-visible" data-screen="title">
        <div class="title-grid"></div>
        <div class="title-copy">
          <div class="eyebrow"><span class="eyebrow-dot"></span> FIELD TEST // OFFLINE ARENA</div>
          <h1>WILDCLAW<span>:</span><br><em>SHARDBOUND</em></h1>
          <p class="lede">A compact hunt for impossible combinations.</p>
          <p class="title-body">Roam the Emberwild basin, pull tiny shardlings into your reach, freeze their momentum, then turn the pack against itself.</p>
          <button class="primary-btn" data-action="start"><span>ENTER THE BASIN</span><b>↗</b></button>
          <div class="title-meta"><span>3 WAVE SANDBOX</span><i></i><span>4 POWERS</span><i></i><span>NO LOADOUT LOCK</span></div>
          <div class="field-manual"><div class="manual-head"><span>FIELD MANUAL // START HERE</span><b>KEYBOARD + MOUSE</b></div><div class="manual-grid"><div><kbd>J</kbd><span>LIGHTSABER</span><small>short-range energy slash</small></div><div><kbd>E</kbd><span>TETHER CABLE</span><small>pull a target close</small></div><div><kbd>R</kbd><span>STASIS FIELD</span><small>freeze a target</small></div><div><kbd>F</kbd><span>KINETIC GRIP</span><small>grab, then auto-fling</small></div></div><div class="manual-tip"><b>C / TAB</b> cycle target <i>·</i> <b>K / RMB</b> heavy saber arc <i>·</i> <b>WASD</b> move <i>·</i> <b>SPACE</b> evade</div></div>
        </div>
        <div class="title-side"><div class="side-kicker">SHARD PROTOCOL 04</div><div class="side-line"></div><div class="side-copy">“The smallest targets make the loudest experiments.”</div><div class="side-stat"><b>01</b><span>SHARDLING SCALE<br>0.6—0.9M</span></div><div class="side-stat"><b>∞</b><span>COMBINATIONS<br>DISCOVERED</span></div></div>
        <div class="title-footer"><span>WILDFIELD RESEARCH ARRAY</span><span>BUILD 0.4.7 // LOCAL</span></div>
      </div>
      <div class="screen screen-pause" data-screen="pause"><div class="pause-card"><div class="eyebrow"><span class="eyebrow-dot"></span> SIGNAL HELD</div><h2>FIELD PAUSED</h2><p>Your shardlings are waiting in the grass.</p><button class="primary-btn" data-action="resume"><span>RESUME HUNT</span><b>↗</b></button><button class="quiet-btn" data-action="title">RETURN TO TITLE</button></div></div>
      <div class="screen screen-results" data-screen="results"><div class="results-card"><div class="eyebrow" id="result-kicker"><span class="eyebrow-dot"></span> FIELD REPORT</div><h2 id="result-title">ARENA CLEARED</h2><p id="result-sub">Every shard dispersed.</p><div class="result-stats"><div><b id="result-score">0</b><span>SCORE</span></div><div><b id="result-defeated">0</b><span>DISPERSED</span></div><div><b id="result-time">0:00</b><span>TIME</span></div><div><b id="result-combo">0</b><span>PEAK COMBO</span></div></div><button class="primary-btn" data-action="start"><span>RUN IT BACK</span><b>↗</b></button><button class="quiet-btn" data-action="title">RETURN TO TITLE</button></div></div>
      <div class="hud" data-screen="hud">
        <div class="hud-top"><div class="brand-chip"><span class="eyebrow-dot"></span><b>WILDCLAW</b><small>SHARDBOUND</small></div><div class="wave-chip"><span>WAVE</span><strong id="wave">— / 3</strong><i id="alive">NO SIGNAL</i></div><div class="score-chip"><small>SCORE</small><strong id="score">000000</strong></div></div>
        <div class="hud-objective"><span class="objective-mark">◈</span><span id="objective">Enter the basin and test your loadout</span></div>
        <div class="vitals"><div class="vital-label"><span>SUIT INTEGRITY</span><b id="hp-label">100 / 100</b></div><div class="bar bar-hp"><i id="hp-fill"></i></div><div class="vital-label stamina-label"><span>STAMINA</span><b id="stamina-label">100 / 100</b></div><div class="bar bar-stamina"><i id="stamina-fill"></i></div></div>
        <div class="reticle"><span></span><b></b><i></i><em></em></div><div class="target-lock"><small>LOCKED SIGNAL</small><b id="target">NO LOCK</b></div>
        <div class="abilities"><div class="ability ability-active" data-ability="blade"><div class="ability-icon icon-blade"></div><div><b>LIGHTSABER</b><small>LMB / J</small></div><em id="cool-blade">READY</em></div><div class="ability" data-ability="cable"><div class="ability-icon icon-cable"></div><div><b>TETHER CABLE</b><small>E / MMB</small></div><em id="cool-cable">READY</em></div><div class="ability" data-ability="stasis"><div class="ability-icon icon-stasis"></div><div><b>STASIS FIELD</b><small>R</small></div><em id="cool-stasis">READY</em></div><div class="ability" data-ability="kinetic"><div class="ability-icon icon-kinetic"></div><div><b>KINETIC GRIP</b><small>F</small></div><em id="cool-kinetic">READY</em></div></div>
        <div class="combo-display"><span>CHAIN</span><b id="combo">—</b></div><div class="combat-cheatsheet"><span><b>J / LMB</b> ARC SLASH</span><span><b>E / MMB</b> TETHER + PULL</span><span><b>R</b> STASIS</span><span><b>F</b> GRAB → FLING</span><span><b>C / TAB</b> TARGET</span></div><div class="hud-bottom"><span>WASD MOVE</span><i></i><span>MOUSE LOOK</span><i></i><span>SPACE EVADE</span><i></i><span>ESC PAUSE</span></div>
        <div class="banner" id="banner"><div class="banner-rule"></div><div><small id="banner-sub">FIELD NOTE</small><strong id="banner-title">SHARDBOUND ONLINE</strong></div></div><div class="toast" id="toast"></div>
      </div>`
    this.title = root.querySelector('[data-screen="title"]')!
    this.pause = root.querySelector('[data-screen="pause"]')!
    this.results = root.querySelector('[data-screen="results"]')!
    this.hud = root.querySelector('[data-screen="hud"]')!
    this.toastEl = root.querySelector('#toast')!
    this.bannerEl = root.querySelector('#banner')!
    this.hpFill = root.querySelector('#hp-fill')!
    this.staminaFill = root.querySelector('#stamina-fill')!
    this.waveEl = root.querySelector('#wave')!
    this.objectiveEl = root.querySelector('#objective')!
    this.aliveEl = root.querySelector('#alive')!
    this.scoreEl = root.querySelector('#score')!
    this.comboEl = root.querySelector('#combo')!
    this.targetEl = root.querySelector('#target')!
    for (const id of ['blade', 'cable', 'stasis', 'kinetic']) this.abilityEls.set(id, root.querySelector(`#cool-${id}`)!)
    root.addEventListener('click', event => {
      const action = (event.target as HTMLElement).closest<HTMLElement>('[data-action]')?.dataset.action
      if (!action) return
      this.audio.unlock()
      if (action === 'start') this.onStart()
      if (action === 'resume') this.onResume()
      if (action === 'title') this.onTitle()
    })
    this.hooks = {
      mode: mode => this.setMode(mode),
      toast: text => this.toast(text),
      banner: (title, sub, tone = 'teal') => this.banner(title, sub, tone),
      hurt: () => { this.root.classList.remove('ui-hurt'); requestAnimationFrame(() => this.root.classList.add('ui-hurt')) },
      results: summary => this.showResults(summary),
    }
  }

  setMode(mode: GameMode): void {
    this.title.classList.toggle('is-visible', mode === 'title')
    this.pause.classList.toggle('is-visible', mode === 'paused')
    this.results.classList.toggle('is-visible', mode === 'ended')
    this.hud.classList.toggle('is-visible', mode !== 'title')
  }

  frame(game: Game): void {
    const state: ArenaHud = game.hud()
    this.hpFill.style.width = `${(state.hp / state.maxHp) * 100}%`
    this.staminaFill.style.width = `${(state.stamina / state.maxStamina) * 100}%`
    this.waveEl.textContent = state.wave ? `${String(state.wave).padStart(2, '0')} / ${state.totalWaves}` : '— / 3'
    this.aliveEl.textContent = state.wave ? `${state.alive} SIGNALS` : 'NO SIGNAL'
    this.objectiveEl.textContent = state.objective
    this.scoreEl.textContent = String(state.score).padStart(6, '0')
    this.targetEl.textContent = state.target
    this.comboEl.textContent = state.combo > 1 ? `x${state.combo}` : '—'
    this.root.querySelector('#hp-label')!.textContent = `${Math.ceil(state.hp)} / ${state.maxHp}`
    this.root.querySelector('#stamina-label')!.textContent = `${Math.ceil(state.stamina)} / ${state.maxStamina}`
    for (const [id, el] of this.abilityEls) {
      const value = state.cooldowns[id as keyof typeof state.cooldowns]
      el.textContent = value > 0.05 ? `${value.toFixed(1)}s` : 'READY'
      el.classList.toggle('is-ready', value <= 0.05)
      this.root.querySelector(`[data-ability="${id}"]`)?.classList.toggle('is-selected', state.selected === id)
    }
  }

  banner(title: string, sub: string, tone: 'teal' | 'amber' | 'coral' = 'teal'): void {
    this.bannerEl.dataset.tone = tone
    this.bannerEl.classList.remove('is-live')
    this.root.querySelector('#banner-title')!.textContent = title
    this.root.querySelector('#banner-sub')!.textContent = sub
    requestAnimationFrame(() => this.bannerEl.classList.add('is-live'))
    window.clearTimeout(this.bannerTimer)
    this.bannerTimer = window.setTimeout(() => this.bannerEl.classList.remove('is-live'), 4200)
  }

  toast(text: string): void {
    this.toastEl.textContent = text
    this.toastEl.classList.remove('is-live')
    requestAnimationFrame(() => this.toastEl.classList.add('is-live'))
    window.setTimeout(() => this.toastEl.classList.remove('is-live'), 2600)
  }

  showResults(summary: ResultSummary): void {
    const won = summary.won
    this.root.querySelector('#result-title')!.textContent = won ? 'ARENA CLEARED' : 'SIGNAL LOST'
    this.root.querySelector('#result-sub')!.textContent = won ? 'Every shard dispersed. The basin is yours to remix.' : 'The swarm overwhelmed the suit. Try a different combination.'
    this.root.querySelector('#result-kicker')!.innerHTML = `<span class="eyebrow-dot"></span> ${won ? 'FIELD REPORT // COMPLETE' : 'FIELD REPORT // ABORTED'}`
    this.root.querySelector('#result-score')!.textContent = String(summary.score).padStart(6, '0')
    this.root.querySelector('#result-defeated')!.textContent = String(summary.defeated)
    this.root.querySelector('#result-time')!.textContent = fmtTime(summary.time)
    this.root.querySelector('#result-combo')!.textContent = `x${summary.peakCombo}`
  }
}
