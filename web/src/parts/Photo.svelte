<script lang="ts">
  import { api, attempt, shrink } from '../lib.svelte'
  import PhotoPick from './PhotoPick.svelte'

  let { url, photo, name, changed }: { url: string; photo: string; name: string; changed: () => unknown } = $props()
  let busy = $state(false)

  async function upload(file: File) {
    busy = true
    await attempt(async () => {
      await api('PUT', url, await shrink(file))
      await changed()
    }, 'Foto gespeichert')
    busy = false
  }

  const remove = () =>
    confirm('Foto löschen?') &&
    attempt(async () => {
      await api('PUT', url)
      await changed()
    }, 'Foto gelöscht')
</script>

{#if photo}<img class="photo" src="/api/photos/{photo}" alt="Foto: {name}" />{/if}
<div class="bar">
  <PhotoPick picked={upload} {busy} />
  {#if photo}<button class="bad" disabled={busy} onclick={remove}>Foto löschen</button>{/if}
</div>
