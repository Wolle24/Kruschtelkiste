<script lang="ts">
  import { api, attempt, shrink } from '../lib.svelte'

  let { url, photo, name, changed, preview = true }:
    { url: string; photo: string; name: string; changed: () => unknown; preview?: boolean } = $props()
  let busy = $state(false)
  let input: HTMLInputElement

  async function upload() {
    const file = input.files?.[0]
    if (!file) return
    busy = true
    await attempt(async () => {
      await api('PUT', url, await shrink(file))
      await changed()
    }, 'Foto gespeichert')
    busy = false
    input.value = ''
  }

  const remove = () =>
    confirm('Foto löschen?') &&
    attempt(async () => {
      await api('PUT', url)
      await changed()
    }, 'Foto gelöscht')
</script>

{#if photo && preview}<img class="photo" src="/api/photos/{photo}" alt="Foto: {name}" />{/if}
<input type="file" accept="image/*" hidden bind:this={input} onchange={upload} />
<div class="bar">
  <button disabled={busy} onclick={() => input.click()}>{busy ? 'Lädt …' : photo ? 'Foto ersetzen' : 'Foto hinzufügen'}</button>
  {#if photo}<button class="bad" onclick={remove}>Foto löschen</button>{/if}
</div>
