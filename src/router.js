import { createRouter, createWebHistory } from 'vue-router'
import HomeView from './views/HomeView.vue'
// Seuls les identifiants, pas le catalogue complet : le routeur est dans le
// bundle d'entrée (voir le plugin leggendo-catalog dans vite.config.js).
import { catalogIds } from 'virtual:catalog'
import { currentUser, authReady } from './lib/auth.js'
import { firebaseReady } from './lib/firebase.js'
import { isAdmin, AI_FEATURES } from './lib/access.js'
import { SITE_URL, DEFAULT_TITLE, DEFAULT_DESCRIPTION, findRoute } from './seo/staticPages.js'
import { LEVEL_LANDING_PAGES } from './seo/landingPages.js'
import { trackPageView } from './lib/analytics.js'
import { notFoundLocation } from './lib/notFound.js'

const catalogIdSet = new Set(catalogIds)

const router = createRouter({
  history: createWebHistory(),
  routes: [
    {
      path: '/',
      name: 'home',
      component: HomeView,
      meta: { ...findRoute('/'), tab: 'home' },
    },
    {
      path: '/textes',
      name: 'library',
      component: () => import('./views/LibraryView.vue'),
      meta: { ...findRoute('/textes'), tab: 'testi' },
    },
    {
      path: '/testo/:id',
      name: 'reader',
      // Chargée à la demande : la page d'accueil n'embarque pas le lecteur
      component: () => import('./views/ReaderView.vue'),
      props: true,
      meta: { tab: 'testi' },
      beforeEnter: async (to) => {
        // Texte du catalogue : toujours accessible, connecté ou non — les
        // métadonnées publiques (titre, niveau, extrait) et un paywall
        // s'affichent si le rôle ne permet pas la lecture complète (voir
        // ReaderView.vue, qui traite le refus de Firestore comme un état
        // d'affichage, pas comme une redirection). Bon pour le SEO : Google
        // et tout visiteur anonyme voient une vraie page, jamais /connexion.
        if (catalogIdSet.has(to.params.id)) return
        if (!firebaseReady) return notFoundLocation(to)
        // Hors catalogue (texte créé par un utilisateur, actualité) :
        // connexion requise ; le rôle exact reste vérifié par les règles
        // Firestore (ex. Notizie réservé à premium_plus/enseignant).
        await authReady
        // Visiteur non connecté : un identifiant inconnu est une page
        // introuvable (404), pas une invitation à se connecter — les textes
        // privés (créés / actualités) ne se partagent pas par lien.
        if (!currentUser.value) return notFoundLocation(to)
      },
    },
    {
      path: '/classici',
      name: 'books',
      component: () => import('./views/BooksView.vue'),
      meta: { ...findRoute('/classici'), tab: 'testi' },
    },
    {
      path: '/classici/:bookId/:chapterId',
      name: 'book-reader',
      component: () => import('./views/BookReaderView.vue'),
      props: true,
      meta: { tab: 'testi' },
      // Chapitre Classici : toujours accessible, comme /testo/:id ci-dessus —
      // BookReaderView affiche les métadonnées publiques (titre, auteur,
      // niveau) et un paywall quand la lecture complète n'est pas autorisée.
    },
    {
      path: '/condividi/:id',
      name: 'shared-text',
      // Lecture publique d'un texte créé et partagé (formule Enseignant) :
      // aucun compte requis, les règles Firestore autorisent la lecture des
      // documents marqués `public: true`.
      component: () => import('./views/ReaderView.vue'),
      props: true,
      meta: { title: 'Texte partagé — Leggendo' },
    },
    ...LEVEL_LANDING_PAGES.map((p) => ({
      path: p.path,
      name: `level-${p.level.toLowerCase()}`,
      component: () => import('./views/LevelLandingView.vue'),
      props: { level: p.level },
      meta: findRoute(p.path),
    })),
    {
      path: '/a-propos',
      name: 'about',
      component: () => import('./views/AboutView.vue'),
      meta: findRoute('/a-propos'),
    },
    {
      path: '/methode',
      name: 'method',
      component: () => import('./views/MethodView.vue'),
      meta: findRoute('/methode'),
    },
    {
      path: '/methodologie',
      name: 'method-text',
      component: () => import('./views/MethodTextView.vue'),
      meta: findRoute('/methodologie'),
    },
    {
      path: '/contact',
      name: 'contact',
      component: () => import('./views/ContactView.vue'),
      meta: { ...findRoute('/contact'), tab: 'profilo' },
    },
    // Vente désactivée (paidPlansEnabled) : la page n'existe pas et l'ancienne
    // URL renvoie à l'accueil — le Caddyfile fait de même en 301 côté serveur.
    // Expression littérale (pas paidPlansEnabled()) : remplacée au build, elle
    // permet à Rollup d'écarter PricingView et Stripe du build gratuit.
    import.meta.env.VITE_PAID_PLANS === 'true'
      ? {
          path: '/abonnement',
          name: 'pricing',
          component: () => import('./views/PricingView.vue'),
          meta: { ...findRoute('/abonnement'), tab: 'profilo' },
        }
      : // Nom conservé : un lien oublié vers { name: 'pricing' } redirige au
        // lieu de faire échouer le rendu (« No match for name »).
        { path: '/abonnement', name: 'pricing', redirect: '/' },
    {
      path: '/connexion',
      name: 'login',
      component: () => import('./views/LoginView.vue'),
      meta: { ...findRoute('/connexion'), tab: 'profilo' },
    },
    {
      path: '/profil',
      name: 'profile',
      component: () => import('./views/ProfileView.vue'),
      meta: { ...findRoute('/profil'), requiresAuth: true, tab: 'profilo' },
    },
    {
      path: '/mentions-legales',
      name: 'legal',
      component: () => import('./views/LegalView.vue'),
      meta: { ...findRoute('/mentions-legales'), tab: 'profilo' },
    },
    {
      path: '/confidentialite',
      alias: '/privacy',
      name: 'privacy',
      component: () => import('./views/PrivacyView.vue'),
      meta: { ...findRoute('/confidentialite'), tab: 'profilo' },
    },
    {
      path: '/conditions',
      name: 'terms',
      component: () => import('./views/TermsView.vue'),
      meta: { ...findRoute('/conditions'), tab: 'profilo' },
    },
    {
      path: '/deleteAccount',
      name: 'delete-account',
      component: () => import('./views/DeleteAccountView.vue'),
      meta: { ...findRoute('/deleteAccount'), tab: 'profilo' },
    },
    {
      path: '/creer-son-texte',
      name: 'create-text',
      component: () => import('./views/CreateTextView.vue'),
      meta: { ...findRoute('/creer-son-texte'), requiresAuth: true, ai: true, tab: 'profilo' },
    },
    {
      path: '/scrivi',
      name: 'write',
      // Production écrite + correction pédagogique (Premium IA) : comme
      // /notizie, la route exige une connexion ; le droit premium_plus/
      // enseignant est tranché par le serveur (POST /leggendo/correct), la
      // vue affiche une bannière de blocage aux autres formules.
      component: () => import('./views/WriteView.vue'),
      meta: {
        title: 'Scrivi — Leggendo',
        ai: true,
        description:
          'Écrivez en italien et recevez une correction pédagogique : erreurs expliquées en français, niveau estimé — formule Premium IA.',
        requiresAuth: true,
        tab: 'profilo',
      },
    },
    {
      path: '/dialogo',
      name: 'dialogue',
      // Dialogue simulé (Phase 7, Premium IA) : même patron que /scrivi — la
      // route exige une connexion ; le droit premium_plus/enseignant est
      // tranché par le serveur (POST /leggendo/dialogue), la vue affiche une
      // bannière de blocage aux autres formules.
      component: () => import('./views/DialogueView.vue'),
      meta: {
        title: 'Dialogo — Leggendo',
        ai: true,
        description:
          "Dialoguez en italien avec l'IA dans des scènes du quotidien (bar, médecin, gare…) : réponses à votre niveau et bilan corrigé — formule Premium IA.",
        requiresAuth: true,
        tab: 'profilo',
      },
    },
    {
      path: '/notizie',
      name: 'news',
      component: () => import('./views/NotizieView.vue'),
      meta: {
        title: 'Notizie — Leggendo',
        ai: true,
        description:
          "Textes d'actualité italienne, suisse et française, générés au fil de leur publication et adaptés à votre niveau — formule Premium+.",
        requiresAuth: true,
        tab: 'testi',
      },
    },
    {
      path: '/mes-textes',
      name: 'my-texts',
      component: () => import('./views/MyTextsView.vue'),
      meta: { ...findRoute('/mes-textes'), requiresAuth: true, tab: 'profilo' },
    },
    {
      path: '/parole',
      name: 'words',
      component: () => import('./views/WordsView.vue'),
      meta: { ...findRoute('/parole'), requiresAuth: true, tab: 'profilo' },
    },
    {
      path: '/vocabolario',
      name: 'vocabulary',
      component: () => import('./views/VocabularyView.vue'),
      meta: { ...findRoute('/vocabolario'), requiresAuth: true, tab: 'lessico' },
    },
    {
      path: '/dialogoparlo',
      name: 'dialogo-parlo',
      component: () => import('./views/DialogoParloView.vue'),
      meta: {
        title: 'DialogoParlo — Leggendo',
        description:
          'Dialogues en italien à écouter (voix homme/femme) : vie quotidienne et histoire, du niveau A1 à C2.',
        tab: 'lessico',
      },
    },
    {
      path: '/dizionario/:word?',
      name: 'dictionary',
      component: () => import('./views/DictionaryView.vue'),
      props: true,
      meta: {
        title: 'Dizionario — Leggendo',
        description:
          'Dictionnaire italien-français : définition, nature grammaticale, exemples et conjugaison pour chaque mot.',
        tab: 'lessico',
      },
    },
    {
      path: '/coniugazione/:verbo',
      name: 'conjugation',
      component: () => import('./views/ConjugationView.vue'),
      props: true,
      meta: {
        title: 'Coniugazione — Leggendo',
        description: 'Tableau de conjugaison complet des verbes italiens.',
        tab: 'lessico',
      },
    },
    {
      path: '/verbi',
      name: 'verbs',
      component: () => import('./views/VerbsView.vue'),
      meta: { ...findRoute('/verbi'), tab: 'lessico' },
    },
    {
      path: '/grammatica',
      name: 'grammar',
      component: () => import('./views/GrammarView.vue'),
      meta: { ...findRoute('/grammatica'), tab: 'lessico' },
    },
    {
      path: '/test-de-niveau',
      name: 'level-test',
      component: () => import('./views/LevelTestView.vue'),
      meta: findRoute('/test-de-niveau'),
    },
    {
      path: '/canzoni',
      name: 'canzoni',
      component: () => import('./views/CanzoniView.vue'),
      meta: { ...findRoute('/canzoni'), tab: 'giochi' },
    },
    {
      path: '/canzoni/:id',
      name: 'canzone',
      component: () => import('./views/CanzoneView.vue'),
      props: true,
      meta: { tab: 'giochi' },
    },
    {
      path: '/giochi',
      name: 'games',
      component: () => import('./views/GameView.vue'),
      meta: { ...findRoute('/giochi'), tab: 'giochi' },
    },
    {
      path: '/admin',
      name: 'admin',
      component: () => import('./views/AdminView.vue'),
      meta: { ...findRoute('/admin'), requiresAuth: true },
      beforeEnter: async () => {
        await authReady
        if (!isAdmin()) return { name: 'home' }
      },
    },
    {
      path: '/admin/mots',
      name: 'admin-words',
      component: () => import('./views/AdminWordsView.vue'),
      meta: { ...findRoute('/admin/mots'), requiresAuth: true },
      beforeEnter: async () => {
        await authReady
        if (!isAdmin()) return { name: 'home' }
      },
    },
    {
      path: '/admin/textes',
      name: 'admin-texts',
      component: () => import('./views/AdminTextsView.vue'),
      meta: { ...findRoute('/admin/textes'), requiresAuth: true },
      beforeEnter: async () => {
        await authReady
        if (!isAdmin()) return { name: 'home' }
      },
    },
    {
      path: '/admin/dizionario',
      name: 'admin-dictionary',
      component: () => import('./views/AdminDictionaryView.vue'),
      meta: { ...findRoute('/admin/dizionario'), requiresAuth: true },
      beforeEnter: async () => {
        await authReady
        if (!isAdmin()) return { name: 'home' }
      },
    },
    {
      path: '/:pathMatch(.*)*',
      name: 'not-found',
      component: () => import('./views/NotFoundView.vue'),
      meta: {
        title: 'Page introuvable — Leggendo',
        description: "Cette page n'existe pas ou plus.",
        noindex: true,
      },
    },
  ],
  scrollBehavior() {
    return { top: 0 }
  },
})

router.beforeEach(async (to) => {
  // Fonctions IA désactivées (AI_FEATURES, voir access.js) : leurs pages
  // n'existent plus, même pour un lien ou un favori ancien.
  if (to.meta.ai && !AI_FEATURES) return { name: 'home' }
  if (!to.meta.requiresAuth || !firebaseReady) return
  // Attendre que Firebase ait restauré la session avant de décider
  await authReady
  if (!currentUser.value) {
    return { name: 'login', query: { redirect: to.fullPath } }
  }
})

function setMeta(title, description) {
  document.title = title || DEFAULT_TITLE
  document
    .querySelector('meta[name="description"]')
    ?.setAttribute('content', description || DEFAULT_DESCRIPTION)
}

// Le lecteur : titre et description tirés de l'index des textes. L'index
// complet (127 kB) est chargé à la demande — il n'entre pas dans le bundle
// d'entrée, et le chunk est de toute façon déjà demandé par ReaderView, qui
// l'importe pour la navigation entre textes. La page prérendue porte déjà les
// bonnes balises : cette mise à jour ne sert qu'à la navigation interne.
async function applyReaderMeta(to) {
  const { default: textsIndex } = await import('./texts/index.json')
  const text = textsIndex.find((t) => t.id === to.params.id)
  // Une autre navigation a pu aboutir pendant le chargement : ne pas écraser
  // le titre de la page réellement affichée.
  if (!text || router.currentRoute.value.fullPath !== to.fullPath) return
  setMeta(
    `${text.title} — texte en italien ${text.level} avec traduction française`,
    `« ${text.excerpt} » — Lisez ce texte en italien (niveau ${text.level}, ~${text.wordCount} mots) avec traduction française au clic et lecture audio.`
  )
}

router.afterEach((to) => {
  setMeta(to.meta.title, to.meta.description)
  if (to.name === 'reader') applyReaderMeta(to)
  // Analytics ne collecte pas automatiquement les navigations d'une SPA (pas
  // de rechargement de page) — seule la toute première vue peut être comptée
  // deux fois (collecte automatique du SDK + cet appel) : à vérifier en
  // GA4 DebugView (voir GPTanalyse.md, § 5).
  trackPageView(to.path, to.meta.title || DEFAULT_TITLE)

  // URL canonique : évite le contenu dupliqué (query strings, redirections)
  // et donne aux moteurs une adresse stable même si le domaine de dev diffère.
  let canonical = document.querySelector('link[rel="canonical"]')
  if (!canonical) {
    canonical = document.createElement('link')
    canonical.setAttribute('rel', 'canonical')
    document.head.appendChild(canonical)
  }
  canonical.setAttribute('href', `${SITE_URL}${to.path}`)

  // Pages privées (compte, admin…) : jamais indexées.
  let robotsTag = document.querySelector('meta[name="robots"]')
  if (to.meta.requiresAuth || to.meta.noindex) {
    if (!robotsTag) {
      robotsTag = document.createElement('meta')
      robotsTag.setAttribute('name', 'robots')
      document.head.appendChild(robotsTag)
    }
    robotsTag.setAttribute('content', 'noindex, nofollow')
  } else if (robotsTag) {
    robotsTag.remove()
  }
})

export default router
