// CantaLingua : chansons d'apprentissage générées localement (canzoni/,
// ACE-Step + Whisper). Le catalogue et l'audio sont des fichiers statiques de
// public/canzoni/, chargés à la demande pour ne rien ajouter au bundle.
import { reactive } from 'vue'

let catalogPromise = null

export function loadCanzoni() {
  if (!catalogPromise) {
    catalogPromise = fetch('/canzoni/canzoni.json')
      .then((r) => {
        if (!r.ok) throw new Error(`HTTP ${r.status}`)
        return r.json()
      })
      .then((d) => d.songs)
      .catch((e) => {
        catalogPromise = null
        throw e
      })
  }
  return catalogPromise
}

const KEY = 'leggendo.canzoni.v1'

function read() {
  try {
    return JSON.parse(localStorage.getItem(KEY)) || {}
  } catch {
    return {}
  }
}

// { [id]: { listened: bool, best: 0..100 } }
export const canzoniProgress = reactive(read())

function save() {
  try {
    localStorage.setItem(KEY, JSON.stringify(canzoniProgress))
  } catch {
    /* stockage indisponible (navigation privée) : progression non gardée */
  }
}

export function markListened(id) {
  canzoniProgress[id] = { ...(canzoniProgress[id] || {}), listened: true }
  save()
}

export function recordScore(id, pct) {
  const prev = canzoniProgress[id] || {}
  canzoniProgress[id] = { ...prev, listened: true, best: Math.max(prev.best || 0, pct) }
  save()
}

// Mots trop courants pour valoir un trou dans l'exercice.
const STOP = new Set(
  'il lo la i gli le un una uno di a da in con su per tra fra e o ma che non mi ti si ci vi è sono sei ho hai ha io tu lui lei noi voi loro del della al alla nel nella sul sulla poi se come mio mia'.split(' ')
)

export function normWord(w) {
  return w
    .toLowerCase()
    .replace(/’/g, "'")
    .normalize('NFC')
    .replace(/[^\p{L}\p{N}']/gu, '')
}

// Un trou par ligne : le mot le plus long hors mots-outils, de préférence un
// mot du vocabulaire de la chanson. Déterministe, pour que le score soit
// comparable d'une session à l'autre.
export function pickGap(line, vocab) {
  const vocabWords = new Set(
    vocab.flatMap((v) => v.it.split(/\s+/)).map(normWord).filter((w) => w.length > 2)
  )
  let best = -1
  let bestScore = -1
  line.words.forEach((w, i) => {
    const n = normWord(w.w).replace(/^[a-z]+'/, '')
    if (n.length < 3 || STOP.has(n)) return
    const score = n.length + (vocabWords.has(normWord(w.w)) ? 6 : 0)
    if (score > bestScore) {
      bestScore = score
      best = i
    }
  })
  return best
}

export function fmtTime(s) {
  const m = Math.floor(s / 60)
  return `${m}:${String(Math.floor(s % 60)).padStart(2, '0')}`
}
