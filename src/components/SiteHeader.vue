<script setup>
import { computed, ref, watch } from 'vue'
import { RouterLink, useRoute } from 'vue-router'
import { currentUser } from '../lib/auth.js'
import { isLoggedIn, isAdmin, isPremiumPlus, AI_FEATURES } from '../lib/access.js'
import { progress } from '../progress.js'
import { isNativeApp } from '../lib/platform.js'

// « Textes » et « Mes mots » ne s'affichent qu'une fois connecté
const loggedIn = computed(() => isLoggedIn())
const admin = computed(() => isAdmin())

// Notizie (Premium+) : lecture asynchrone des custom claims, pas réactive
// à isLoggedIn() — on la relit à chaque connexion/déconnexion.
const premiumPlus = ref(false)
watch(
  currentUser,
  async (user) => {
    premiumPlus.value = user ? await isPremiumPlus() : false
  },
  { immediate: true }
)

// Menu compact (mobile) : replié par défaut, fermé à chaque navigation
const menuOpen = ref(false)
const route = useRoute()
watch(() => route.fullPath, () => (menuOpen.value = false))

// Sous-menu « Lessico » : regroupe les outils lexicaux pour désencombrer la barre
const dictMenuOpen = ref(false)
const dictMenuEl = ref(null)
const dictNames = ['dictionary', 'verbs', 'grammar', 'vocabulary', 'dialogo-parlo']
const dictActive = computed(() => dictNames.includes(route.name))
watch(() => route.fullPath, () => (dictMenuOpen.value = false))

// Sous-menu « Scrivi » : regroupe les outils d'écriture pour désencombrer la barre
const writeMenuOpen = ref(false)
const writeMenuEl = ref(null)
const writeNames = ['create-text', 'write', 'dialogue']
const writeActive = computed(() => writeNames.includes(route.name))
watch(() => route.fullPath, () => (writeMenuOpen.value = false))

// Fermeture au clic extérieur : le focusout ne suffit pas, les liens ne
// reçoivent pas le focus au clic sous Safari/Firefox (macOS)
function onDocumentClick(event) {
  if (dictMenuOpen.value && !dictMenuEl.value?.contains(event.target)) {
    dictMenuOpen.value = false
  }
  if (writeMenuOpen.value && !writeMenuEl.value?.contains(event.target)) {
    writeMenuOpen.value = false
  }
}
watch(dictMenuOpen, (open) => {
  if (open) document.addEventListener('click', onDocumentClick)
  else document.removeEventListener('click', onDocumentClick)
})
watch(writeMenuOpen, (open) => {
  if (open) document.addEventListener('click', onDocumentClick)
  else document.removeEventListener('click', onDocumentClick)
})
</script>

<template>
  <!-- Barre de navigation commune à toutes les pages (source unique).
       Masquée en app native : remplacée par NativeTabBar (App.vue), voir
       « Optimisation Mobile.md » Phase 1. -->
  <header v-if="!isNativeApp" class="chrome">
    <div class="chrome-bar">
      <RouterLink class="chrome-brand" :to="{ name: 'home' }">Legg<em>endo</em></RouterLink>
      <button
        class="menu-toggle"
        type="button"
        aria-label="Ouvrir le menu de navigation"
        :aria-expanded="menuOpen"
        aria-controls="chrome-nav"
        @click="menuOpen = !menuOpen"
      >
        <span class="menu-icon" :class="{ open: menuOpen }" aria-hidden="true">
          <span></span><span></span><span></span>
        </span>
      </button>
    </div>
    <nav id="chrome-nav" class="chrome-nav" :class="{ open: menuOpen }">
      <RouterLink :to="{ name: 'home' }">Accueil</RouterLink>
      <RouterLink :to="{ name: 'library' }" title="Textes"><span lang="it">Testi</span></RouterLink>
      <RouterLink :to="{ name: 'books' }" title="Classiques de la littérature"><span lang="it">Classici</span></RouterLink>
      <RouterLink :to="{ name: 'games' }" title="Jeux"><span lang="it">Giochi</span></RouterLink>
      <RouterLink :to="{ name: 'canzoni' }" title="Apprendre en chansons"><span lang="it">Canzoni</span></RouterLink>
      <RouterLink :to="{ name: 'about' }">À propos</RouterLink>
      <RouterLink :to="{ name: 'method' }">Méthode</RouterLink>
      <div
        v-if="loggedIn && AI_FEATURES"
        ref="writeMenuEl"
        class="chrome-dropdown"
        :class="{ open: writeMenuOpen, active: writeActive }"
      >
        <button
          type="button"
          class="chrome-dropdown-toggle"
          :aria-expanded="writeMenuOpen"
          @click="writeMenuOpen = !writeMenuOpen"
        >
          <span lang="it" title="Écrire">Scrivi</span> <span class="caret" aria-hidden="true">▾</span>
        </button>
        <div class="chrome-dropdown-menu">
          <RouterLink v-if="AI_FEATURES" :to="{ name: 'create-text' }" title="Créer son texte"><span lang="it">Crea il tuo testo</span></RouterLink>
          <RouterLink v-if="premiumPlus" :to="{ name: 'write' }" title="Écrire"><span lang="it">Scrivi</span></RouterLink>
          <RouterLink v-if="premiumPlus" :to="{ name: 'dialogue' }" title="Dialogue"><span lang="it">Dialogo</span></RouterLink>
        </div>
      </div>
      <RouterLink v-if="premiumPlus" :to="{ name: 'news' }" title="Actualités"><span lang="it">Notizie</span></RouterLink>
      <div ref="dictMenuEl" class="chrome-dropdown" :class="{ open: dictMenuOpen, active: dictActive }">
        <button
          type="button"
          class="chrome-dropdown-toggle"
          :aria-expanded="dictMenuOpen"
          @click="dictMenuOpen = !dictMenuOpen"
        >
          <span lang="it" title="Lexique">Lessico</span> <span class="caret" aria-hidden="true">▾</span>
        </button>
        <div class="chrome-dropdown-menu">
          <RouterLink :to="{ name: 'dictionary' }" title="Dictionnaire"><span lang="it">Dizionario</span></RouterLink>
          <RouterLink :to="{ name: 'verbs' }" title="Verbes"><span lang="it">Verbi</span></RouterLink>
          <RouterLink :to="{ name: 'grammar' }" title="Grammaire"><span lang="it">Grammatica</span></RouterLink>
          <RouterLink v-if="loggedIn" :to="{ name: 'vocabulary' }" title="Vocabulaire"><span lang="it">Vocabolario</span></RouterLink>
          <RouterLink :to="{ name: 'dialogo-parlo' }" title="Dialogue oral"><span lang="it">DialogoParlo</span></RouterLink>
        </div>
      </div>
      <RouterLink v-if="loggedIn" :to="{ name: 'words' }">
        ☆ Mes mots<span v-if="progress.favorites.length" class="count">{{
          progress.favorites.length
        }}</span>
      </RouterLink>
      <RouterLink v-if="admin" :to="{ name: 'admin' }">⚙ Admin</RouterLink>
      <RouterLink v-if="currentUser" class="nav-auth" :to="{ name: 'profile' }">
        {{ currentUser.displayName || 'Profil' }}
      </RouterLink>
      <RouterLink v-else class="nav-auth" :to="{ name: 'login' }">Connexion</RouterLink>
    </nav>
  </header>
</template>

<style scoped>
.chrome {
  position: relative;
  z-index: 60;
  padding: 1.1rem 1.5rem 0;
}

.chrome-bar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 1rem;
}

.chrome-brand {
  color: #2c2620;
  text-decoration: none;
  font-family: 'Georgia', 'Times New Roman', serif;
  font-size: 1.25rem;
  font-weight: 700;
  letter-spacing: 1px;
}

.chrome-brand em {
  color: #8f5220;
  font-style: italic;
}

/* Bouton hamburger : masqué sur desktop, affiché en dessous du seuil mobile */
.menu-toggle {
  display: none;
  align-items: center;
  justify-content: center;
  width: 44px;
  height: 44px;
  border: none;
  background: transparent;
  cursor: pointer;
  padding: 0;
}

.menu-icon {
  position: relative;
  display: block;
  width: 22px;
  height: 16px;
}

.menu-icon span {
  position: absolute;
  left: 0;
  width: 100%;
  height: 2px;
  border-radius: 2px;
  background: #2c2620;
  transition: transform 0.18s, opacity 0.18s, top 0.18s;
}

.menu-icon span:nth-child(1) { top: 0; }
.menu-icon span:nth-child(2) { top: 7px; }
.menu-icon span:nth-child(3) { top: 14px; }

.menu-icon.open span:nth-child(1) {
  top: 7px;
  transform: rotate(45deg);
}

.menu-icon.open span:nth-child(2) {
  opacity: 0;
}

.menu-icon.open span:nth-child(3) {
  top: 7px;
  transform: rotate(-45deg);
}

.chrome-nav {
  display: flex;
  flex-wrap: wrap;
  justify-content: flex-end;
  align-items: center;
  gap: 0.3rem 1.1rem;
  margin-top: 0.6rem;
}

.chrome-nav a {
  display: flex;
  align-items: center;
  min-height: 44px;
  color: #6b6156;
  text-decoration: none;
  font-size: 0.92rem;
  padding: 0.2rem 0;
  border-bottom: 2px solid transparent;
  transition: color 0.12s;
}

.chrome-nav a:hover {
  color: #8f5220;
}

.chrome-nav a.router-link-exact-active {
  color: #8f5220;
  border-bottom-color: #8f5220;
}

.nav-auth {
  font-weight: 700;
}

.chrome-dropdown {
  position: relative;
}

.chrome-dropdown-toggle {
  display: flex;
  align-items: center;
  gap: 0.25rem;
  min-height: 44px;
  color: #6b6156;
  background: transparent;
  border: none;
  border-bottom: 2px solid transparent;
  font-size: 0.92rem;
  font-family: inherit;
  padding: 0.2rem 0;
  cursor: pointer;
  transition: color 0.12s;
}

.chrome-dropdown-toggle:hover,
.chrome-dropdown.open .chrome-dropdown-toggle {
  color: #8f5220;
}

.chrome-dropdown.active .chrome-dropdown-toggle {
  color: #8f5220;
  border-bottom-color: #8f5220;
}

.caret {
  font-size: 0.7em;
  transition: transform 0.15s;
}

.chrome-dropdown.open .caret {
  transform: rotate(180deg);
}

.chrome-dropdown-menu {
  display: none;
  position: absolute;
  top: 100%;
  right: 0;
  flex-direction: column;
  min-width: 10rem;
  margin-top: 0.3rem;
  padding: 0.4rem;
  background: #fffaf3;
  border: 1px solid rgba(176, 105, 46, 0.2);
  border-radius: 10px;
  box-shadow: 0 6px 20px rgba(44, 38, 32, 0.12);
  z-index: 3;
}

.chrome-dropdown.open .chrome-dropdown-menu {
  display: flex;
}

.chrome-dropdown-menu a {
  min-height: 38px;
  padding: 0.2rem 0.4rem;
  border-bottom: none !important;
  border-radius: 6px;
}

.chrome-dropdown-menu a:hover {
  background: rgba(176, 105, 46, 0.08);
}

.count {
  display: inline-block;
  min-width: 1.3em;
  text-align: center;
  margin-left: 0.3rem;
  padding: 0.05rem 0.3rem;
  border-radius: 999px;
  background: #8f5220;
  color: #faf6f0;
  font-size: 0.72rem;
  font-weight: 700;
}

/* --- Mobile : menu replié en hamburger --- */
@media (max-width: 640px) {
  .menu-toggle {
    display: inline-flex;
  }

  .chrome-nav {
    display: none;
    flex-direction: column;
    align-items: stretch;
    gap: 0;
    margin-top: 0.8rem;
    padding-bottom: 0.6rem;
    border-top: 1px solid rgba(176, 105, 46, 0.2);
  }

  .chrome-nav.open {
    display: flex;
    position: relative;
    z-index: 1;
    background: #faf6f0;
    padding: 0 0.5rem 0.6rem;
    box-shadow: 0 12px 24px rgba(44, 38, 32, 0.12);
  }

  .chrome-nav a {
    justify-content: flex-start;
    padding: 0.5rem 0.2rem;
    border-bottom: 1px solid rgba(176, 105, 46, 0.12);
  }

  .chrome-nav a.router-link-exact-active {
    border-bottom-color: rgba(176, 105, 46, 0.12);
  }

  .chrome-dropdown-toggle {
    display: none;
  }

  .chrome-dropdown-menu {
    display: flex;
    position: static;
    flex-direction: column;
    margin: 0;
    padding: 0 0 0 1rem;
    border: none;
    box-shadow: none;
    background: transparent;
  }

  .chrome-dropdown-menu a {
    justify-content: flex-start;
    padding: 0.5rem 0.2rem;
    border-bottom: 1px solid rgba(176, 105, 46, 0.12) !important;
  }
}
</style>
