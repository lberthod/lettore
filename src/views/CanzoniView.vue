<script setup>
import { onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import SceneLayout from '../components/SceneLayout.vue'
import { canzoniProgress, fmtTime, loadCanzoni } from '../lib/canzoni.js'

const songs = ref([])
const error = ref('')
const loading = ref(true)

onMounted(async () => {
  try {
    songs.value = await loadCanzoni()
  } catch {
    error.value = 'Impossible de charger les chansons. Vérifiez votre connexion.'
  } finally {
    loading.value = false
  }
})
</script>

<template>
  <SceneLayout title="Canta" accent="Lingua" tagline="Apprendre l'italien en chantant" wide>
    <p class="intro">
      Vingt chansons originales, simples et lentes, pour fixer le vocabulaire
      de base en chantant. Les paroles défilent en karaoké avec la traduction ;
      un clic sur une ligne la rejoue. Ensuite, testez-vous avec le mode
      <strong>paroles à trous</strong>.
    </p>

    <p v-if="loading" class="empty">Chargement…</p>
    <p v-else-if="error" class="empty">{{ error }}</p>

    <div v-else class="grid">
      <RouterLink
        v-for="s in songs"
        :key="s.id"
        class="card"
        :to="{ name: 'canzone', params: { id: s.id } }"
      >
        <span class="num">{{ String(s.n).padStart(2, '0') }}</span>
        <h3 lang="it">{{ s.title }}</h3>
        <p class="fr">{{ s.title_fr }}</p>
        <p class="meta">{{ s.level }} · {{ s.theme }} · {{ fmtTime(s.duration) }}</p>
        <p v-if="canzoniProgress[s.id]" class="progress">
          <template v-if="canzoniProgress[s.id].best != null">★ {{ canzoniProgress[s.id].best }} % aux trous</template>
          <template v-else>♪ Écoutée</template>
        </p>
      </RouterLink>
    </div>
  </SceneLayout>
</template>

<style scoped>
.intro {
  max-width: 46rem;
  margin: 0 auto 1.6rem;
  text-align: center;
  color: #6b6156;
}

.empty {
  text-align: center;
  color: #6b6156;
  padding: 2rem 0;
}

.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
  gap: 1rem;
}

.card {
  position: relative;
  display: block;
  padding: 1.1rem 1.2rem;
  border: 1px solid rgba(176, 105, 46, 0.25);
  border-radius: 16px;
  background: rgba(255, 253, 248, 0.85);
  text-decoration: none;
  color: inherit;
  transition: transform 0.15s, box-shadow 0.15s, border-color 0.15s;
}

.card:hover {
  transform: translateY(-3px);
  box-shadow: 0 10px 26px rgba(111, 71, 34, 0.16);
  border-color: #8f5220;
}

.num {
  position: absolute;
  top: 0.8rem;
  right: 1rem;
  font-family: 'Georgia', serif;
  font-size: 1.3rem;
  color: rgba(176, 105, 46, 0.35);
}

.card h3 {
  margin: 0 2rem 0.15rem 0;
  font-family: 'Georgia', 'Times New Roman', serif;
  color: #2c2620;
}

.fr {
  margin: 0 0 0.5rem;
  font-size: 0.88rem;
  color: #8a5a2b;
}

.meta {
  margin: 0;
  font-size: 0.8rem;
  color: #6b6156;
}

.progress {
  margin: 0.5rem 0 0;
  font-size: 0.8rem;
  font-weight: 700;
  color: #4a7c59;
}

@media (max-width: 480px) {
  .grid {
    grid-template-columns: repeat(2, 1fr);
    gap: 0.6rem;
  }

  .card {
    padding: 0.8rem 0.9rem;
  }

  .card h3 {
    font-size: 0.95rem;
  }

  .meta {
    display: none;
  }
}
</style>
