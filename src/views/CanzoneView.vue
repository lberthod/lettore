<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { RouterLink } from 'vue-router'
import SceneLayout from '../components/SceneLayout.vue'
import {
  canzoniProgress,
  fmtTime,
  loadCanzoni,
  markListened,
  normWord,
  pickGap,
  recordScore,
} from '../lib/canzoni.js'

const props = defineProps({ id: { type: String, required: true } })

const song = ref(null)
const songs = ref([])
const error = ref('')
const audio = ref(null)
const lyricsBox = ref(null)

const playing = ref(false)
const t = ref(0)
const mode = ref('karaoke') // 'karaoke' | 'trous'
const showFr = ref(true)
const pauseEachLine = ref(false)
const loopLine = ref(-1)
const slow = ref(false)

const answers = ref({})
const checked = ref(false)
// Première ligne dont la fin doit encore déclencher une pause.
let pauseFrom = 0
let pauseBeforeTrous = false
let raf = 0

async function load() {
  error.value = ''
  song.value = null
  try {
    songs.value = await loadCanzoni()
    song.value = songs.value.find((s) => s.id === props.id) || null
    if (!song.value) error.value = 'Chanson introuvable.'
    else document.title = `${song.value.title} — CantaLingua — Leggendo`
  } catch {
    error.value = 'Impossible de charger la chanson. Vérifiez votre connexion.'
  }
  resetGaps()
  loopLine.value = -1
  pauseFrom = 0
  t.value = 0
  playing.value = false
}
watch(() => props.id, load, { immediate: true })

const lines = computed(() => song.value?.lines || [])
const gaps = computed(() => lines.value.map((l) => pickGap(l, song.value?.vocab || [])))

const activeLine = computed(() => {
  const ls = lines.value
  let idx = -1
  for (let i = 0; i < ls.length; i++) {
    if (ls[i].s <= t.value + 0.05) idx = i
    else break
  }
  if (idx >= 0 && t.value > ls[idx].e + 1.5 && (idx + 1 >= ls.length || t.value < ls[idx + 1].s - 0.4)) return -1
  return idx
})

function wordState(line, w) {
  if (w.s == null) return ''
  if (t.value >= w.e) return 'sung'
  if (t.value >= w.s) return 'now'
  return ''
}

const neighbours = computed(() => {
  const i = songs.value.findIndex((s) => s.id === props.id)
  return { prev: songs.value[i - 1], next: songs.value[i + 1] }
})

// Fin de ligne pour la pause : juste avant la ligne suivante quand les deux
// s'enchaînent sans silence (plus de la moitié des cas).
function pauseTime(i) {
  const l = lines.value[i]
  const next = lines.value[i + 1]
  return next ? Math.max(l.s + 0.3, Math.min(l.e + 0.15, next.s - 0.08)) : l.e + 0.15
}

function tick() {
  const a = audio.value
  if (!a) return
  const before = t.value
  t.value = a.currentTime
  const ls = lines.value
  if (loopLine.value >= 0) {
    const l = ls[loopLine.value]
    if (t.value > l.e + 0.35 || t.value < l.s - 1.5) a.currentTime = Math.max(0, l.s - 0.25)
  } else if (pauseEachLine.value) {
    const i = ls.findIndex((_, k) => k >= pauseFrom && before < pauseTime(k) && t.value >= pauseTime(k))
    if (i >= 0) {
      pauseFrom = i + 1
      a.pause()
    }
  }
  if (song.value && t.value > song.value.duration * 0.85 && !canzoniProgress[song.value.id]?.listened) {
    markListened(song.value.id)
  }
  if (playing.value) raf = requestAnimationFrame(tick)
}

function onPlay() {
  playing.value = true
  cancelAnimationFrame(raf)
  raf = requestAnimationFrame(tick)
}
function onPause() {
  playing.value = false
  cancelAnimationFrame(raf)
  if (audio.value) t.value = audio.value.currentTime
}
function onEnded() {
  onPause()
  if (song.value) markListened(song.value.id)
}

function toggle() {
  const a = audio.value
  if (!a) return
  if (a.paused) a.play()
  else a.pause()
}

function seekLine(i) {
  const a = audio.value
  if (!a) return
  pauseFrom = i
  a.currentTime = Math.max(0, lines.value[i].s - 0.25)
  t.value = a.currentTime
  if (a.paused) a.play()
}

function setLoop(i) {
  loopLine.value = loopLine.value === i ? -1 : i
  if (loopLine.value >= 0) seekLine(i)
}

function onSeek(e) {
  const a = audio.value
  if (!a) return
  a.currentTime = Number(e.target.value)
  t.value = a.currentTime
  pauseFrom = 0
}

watch(slow, (v) => {
  if (audio.value) audio.value.playbackRate = v ? 0.8 : 1
})

// Garde la ligne chantée visible dans le cadre des paroles.
watch(activeLine, async (i) => {
  if (i < 0 || !lyricsBox.value) return
  await nextTick()
  const el = lyricsBox.value.querySelector(`[data-line="${i}"]`)
  if (!el) return
  const box = lyricsBox.value
  const top = el.offsetTop - box.offsetTop - box.clientHeight / 2 + el.clientHeight / 2
  box.scrollTo({ top, behavior: 'smooth' })
})

function resetGaps() {
  answers.value = {}
  checked.value = false
}

function isRight(i) {
  const g = gaps.value[i]
  if (g < 0) return true
  return normWord(answers.value[i] || '') === normWord(lines.value[i].words[g].w)
}

const gapCount = computed(() => gaps.value.filter((g) => g >= 0).length)
const score = computed(() => {
  if (!gapCount.value) return 0
  const ok = gaps.value.filter((g, i) => g >= 0 && isRight(i)).length
  return Math.round((100 * ok) / gapCount.value)
})

function check() {
  checked.value = true
  if (song.value) recordScore(song.value.id, score.value)
}

function startKaraoke() {
  if (mode.value === 'trous') pauseEachLine.value = pauseBeforeTrous
  mode.value = 'karaoke'
}

function startTrous() {
  if (mode.value !== 'trous') pauseBeforeTrous = pauseEachLine.value
  mode.value = 'trous'
  resetGaps()
  pauseEachLine.value = true
  showFr.value = true
}

// « quanto costa? » → « costa »
function dictWord(it) {
  return it.replace(/[?!.…]/g, '').split(/[\s,/]+/).filter(Boolean).pop()
}

function hint(w) {
  const clean = w.replace(/[^\p{L}']/gu, '')
  return clean[0] + '…'
}

onBeforeUnmount(() => cancelAnimationFrame(raf))
</script>

<template>
  <SceneLayout :title="song ? song.title : 'Canta'" :accent="song ? '' : 'Lingua'" wide compact>
    <p class="crosslink">
      <RouterLink :to="{ name: 'canzoni' }">← Toutes les chansons</RouterLink>
    </p>

    <p v-if="error" class="empty">{{ error }}</p>
    <p v-else-if="!song" class="empty">Chargement…</p>

    <div v-else class="layout">
      <header class="head">
        <p class="fr-title">{{ song.title_fr }}</p>
        <p class="meta">
          Niveau {{ song.level }} · {{ song.theme }}
          <span v-if="canzoniProgress[song.id]?.best != null"> · meilleur score {{ canzoniProgress[song.id].best }} %</span>
        </p>
      </header>

      <div class="player">
        <audio
          ref="audio"
          :src="song.audio"
          preload="auto"
          @play="onPlay"
          @pause="onPause"
          @ended="onEnded"
          @loadedmetadata="slow && (audio.playbackRate = 0.8)"
        />
        <button class="play" type="button" :aria-label="playing ? 'Pause' : 'Lecture'" @click="toggle">
          {{ playing ? '❚❚' : '▶' }}
        </button>
        <input
          class="seek"
          type="range"
          min="0"
          :max="song.duration"
          step="0.1"
          :value="t"
          aria-label="Position"
          @input="onSeek"
        />
        <span class="time">{{ fmtTime(t) }} / {{ fmtTime(song.duration) }}</span>
      </div>

      <div class="modes" role="tablist">
        <button type="button" role="tab" :aria-selected="mode === 'karaoke'" :class="{ on: mode === 'karaoke' }" @click="startKaraoke">
          🎤 Karaoké
        </button>
        <button type="button" role="tab" :aria-selected="mode === 'trous'" :class="{ on: mode === 'trous' }" @click="startTrous">
          ✍️ Paroles à trous
        </button>
      </div>

      <div class="options">
        <label><input v-model="showFr" type="checkbox" /> Traduction</label>
        <label><input v-model="slow" type="checkbox" /> Ralenti</label>
        <label><input v-model="pauseEachLine" type="checkbox" /> Pause après chaque ligne</label>
      </div>

      <p v-if="mode === 'trous'" class="tip">
        Écoutez, puis complétez le mot manquant de chaque ligne. La lecture
        s'arrête à la fin de chaque ligne ; cliquez sur ↻ pour la réécouter.
      </p>

      <ol ref="lyricsBox" class="lyrics" lang="it">
        <li
          v-for="(line, i) in lines"
          :key="i"
          :data-line="i"
          :class="{ active: i === activeLine, past: activeLine > i, looping: loopLine === i }"
        >
          <div class="row">
            <!-- Un champ de saisie dans un <button> est invalide et inutilisable sous Firefox. -->
            <component
              :is="mode === 'trous' ? 'div' : 'button'"
              class="line-btn"
              :type="mode === 'trous' ? undefined : 'button'"
              title="Rejouer cette ligne"
              @click="seekLine(i)"
            >
              <template v-for="(w, j) in line.words" :key="j">
                <template v-if="mode === 'trous' && j === gaps[i]">
                  <input
                    v-model="answers[i]"
                    class="gap"
                    :class="{ ok: checked && isRight(i), ko: checked && !isRight(i) }"
                    :placeholder="hint(w.w)"
                    :size="Math.max(4, w.w.length)"
                    autocapitalize="off"
                    autocomplete="off"
                    spellcheck="false"
                    :aria-label="`Mot manquant ligne ${i + 1}`"
                    @click.stop
                    @keydown.enter="seekLine(Math.min(i + 1, lines.length - 1))"
                  /><span v-if="checked && !isRight(i)" class="answer">{{ w.w }}</span><span>{{ ' ' }}</span>
                </template>
                <span v-else class="w" :class="wordState(line, w)">{{ w.w + ' ' }}</span>
              </template>
            </component>
            <button class="loop" type="button" :class="{ on: loopLine === i }" :title="loopLine === i ? 'Arrêter la boucle' : 'Répéter cette ligne en boucle'" @click="setLoop(i)">↻</button>
          </div>
          <p v-if="showFr" class="tr" lang="fr">{{ line.fr }}</p>
        </li>
      </ol>

      <div v-if="mode === 'trous'" class="check">
        <button v-if="!checked" type="button" class="primary" @click="check">Vérifier mes réponses</button>
        <template v-else>
          <p class="score">Score : <strong>{{ score }} %</strong> ({{ gapCount }} mots)</p>
          <button type="button" class="primary" @click="resetGaps">Recommencer</button>
        </template>
      </div>

      <section class="side">
        <h2>Vocabulaire</h2>
        <ul class="vocab">
          <li v-for="v in song.vocab" :key="v.it">
            <RouterLink :to="{ name: 'dictionary', params: { word: dictWord(v.it) } }" lang="it">{{ v.it }}</RouterLink>
            <span>{{ v.fr }}</span>
          </li>
        </ul>
        <h2>Grammaire</h2>
        <p class="grammar">{{ song.grammar }}</p>
      </section>

      <nav class="pager">
        <RouterLink v-if="neighbours.prev" :to="{ name: 'canzone', params: { id: neighbours.prev.id } }">← {{ neighbours.prev.title }}</RouterLink>
        <span v-else />
        <RouterLink v-if="neighbours.next" :to="{ name: 'canzone', params: { id: neighbours.next.id } }">{{ neighbours.next.title }} →</RouterLink>
      </nav>
    </div>
  </SceneLayout>
</template>

<style scoped>
.crosslink {
  margin: 0 auto 0.6rem;
  font-size: 0.85rem;
  text-align: center;
}
.crosslink a {
  color: #8f5220;
  font-weight: 600;
  text-decoration: none;
  border-bottom: 1px solid rgba(176, 105, 46, 0.4);
}
.empty {
  text-align: center;
  color: #6b6156;
  padding: 2rem 0;
}
.layout {
  max-width: 46rem;
  margin: 0 auto;
}
.head {
  text-align: center;
}
.fr-title {
  margin: 0;
  font-size: 1.05rem;
  color: #8a5a2b;
}
.meta {
  margin: 0.2rem 0 1rem;
  font-size: 0.85rem;
  color: #6b6156;
}
.player {
  position: sticky;
  top: 0.5rem;
  z-index: 2;
  display: flex;
  align-items: center;
  gap: 0.7rem;
  padding: 0.6rem 0.9rem;
  border-radius: 999px;
  background: rgba(255, 253, 248, 0.96);
  border: 1px solid rgba(176, 105, 46, 0.3);
  box-shadow: 0 6px 18px rgba(111, 71, 34, 0.12);
}
.play {
  flex: none;
  width: 2.6rem;
  height: 2.6rem;
  border-radius: 50%;
  border: none;
  background: #b0692e;
  color: #fff;
  font-size: 1rem;
  cursor: pointer;
}
.seek {
  flex: 1;
  accent-color: #b0692e;
}
.time {
  flex: none;
  font-size: 0.8rem;
  font-variant-numeric: tabular-nums;
  color: #6b6156;
}
.modes {
  display: flex;
  justify-content: center;
  gap: 0.5rem;
  margin: 1rem 0 0.5rem;
}
.modes button {
  padding: 0.45rem 1rem;
  border-radius: 999px;
  border: 1px solid rgba(176, 105, 46, 0.35);
  background: transparent;
  color: #8f5220;
  font-weight: 600;
  cursor: pointer;
}
.modes button.on {
  background: #8f5220;
  color: #fff;
}
.options {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 0.4rem 1.1rem;
  font-size: 0.85rem;
  color: #6b6156;
}
.tip {
  margin: 0.8rem 0 0;
  font-size: 0.85rem;
  text-align: center;
  color: #6b6156;
}
.lyrics {
  list-style: none;
  margin: 1rem 0;
  padding: 0.5rem;
  max-height: 60vh;
  overflow-y: auto;
  border-radius: 16px;
  background: rgba(255, 253, 248, 0.85);
  border: 1px solid rgba(176, 105, 46, 0.2);
}
.lyrics li {
  padding: 0.45rem 0.6rem;
  border-radius: 10px;
  transition: background 0.2s;
}
.lyrics li.active {
  background: rgba(176, 105, 46, 0.12);
}
.lyrics li.looping {
  outline: 2px dashed rgba(176, 105, 46, 0.5);
}
.row {
  display: flex;
  align-items: flex-start;
  gap: 0.4rem;
}
.line-btn {
  flex: 1;
  text-align: left;
  border: none;
  background: none;
  padding: 0;
  font: inherit;
  font-family: 'Georgia', 'Times New Roman', serif;
  font-size: 1.15rem;
  line-height: 1.6;
  color: #2c2620;
  cursor: pointer;
}
.lyrics li.past .line-btn {
  color: #8b8177;
}
.w {
  transition: color 0.1s;
}
.lyrics li.active .w.sung {
  color: #b0692e;
}
.lyrics li.active .w.now {
  color: #b0692e;
  text-decoration: underline;
  text-underline-offset: 4px;
}
.loop {
  flex: none;
  width: 1.9rem;
  height: 1.9rem;
  border-radius: 50%;
  border: 1px solid rgba(176, 105, 46, 0.3);
  background: transparent;
  color: #8f5220;
  cursor: pointer;
  opacity: 0.55;
}
.lyrics li:hover .loop,
.lyrics li.active .loop,
.loop.on {
  opacity: 1;
}
.loop.on {
  background: #8f5220;
  color: #fff;
}
.tr {
  margin: 0.1rem 0 0;
  font-size: 0.85rem;
  color: #8a5a2b;
}
.gap {
  font: inherit;
  font-size: 1rem;
  padding: 0 0.3rem;
  border: none;
  border-bottom: 2px solid #b0692e;
  background: rgba(176, 105, 46, 0.08);
  color: #2c2620;
  border-radius: 4px 4px 0 0;
}
.gap.ok {
  border-color: #4a7c59;
  background: rgba(74, 124, 89, 0.15);
}
.gap.ko {
  border-color: #b03a2e;
  background: rgba(176, 58, 46, 0.1);
}
.answer {
  margin-left: 0.3rem;
  font-size: 0.9rem;
  color: #4a7c59;
  font-weight: 700;
}
.check {
  text-align: center;
  margin-bottom: 1.5rem;
}
.primary {
  padding: 0.6rem 1.4rem;
  border-radius: 999px;
  border: none;
  background: #b0692e;
  color: #fff;
  font-weight: 700;
  cursor: pointer;
}
.score {
  font-size: 1.1rem;
}
.side h2 {
  font-family: 'Georgia', serif;
  font-size: 1.1rem;
  color: #2c2620;
  margin: 1.2rem 0 0.5rem;
}
.vocab {
  list-style: none;
  padding: 0;
  margin: 0;
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(200px, 1fr));
  gap: 0.3rem 1rem;
}
.vocab li {
  display: flex;
  gap: 0.5rem;
  font-size: 0.9rem;
}
.vocab a {
  color: #8f5220;
  font-weight: 700;
  text-decoration: none;
}
.vocab span {
  color: #6b6156;
}
.grammar {
  margin: 0;
  color: #4a4038;
}
.pager {
  display: flex;
  justify-content: space-between;
  margin: 1.8rem 0 0.5rem;
  font-size: 0.9rem;
}
.pager a {
  color: #8f5220;
  text-decoration: none;
  font-weight: 600;
}
@media (max-width: 480px) {
  .line-btn {
    font-size: 1.02rem;
  }
  .lyrics {
    max-height: 55vh;
  }
}
</style>
