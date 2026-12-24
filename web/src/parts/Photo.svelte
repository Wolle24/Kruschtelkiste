<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import ImageOff from '@lucide/svelte/icons/image-off'
  import { api, ask, attempt, shrink } from '../lib.svelte'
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

  const remove = async () =>
    (await ask({ title: 'Foto löschen?', action: 'Löschen', danger: true })) &&
    attempt(async () => {
      await api('PUT', url)
      await changed()
    }, 'Foto gelöscht')
</script>

{#if photo}<img class="mb-3 max-h-96 w-full rounded-2xl object-cover" src="/api/photos/{photo}" alt="Foto: {name}" />{/if}
<div class="flex flex-wrap gap-2">
  <PhotoPick picked={upload} {busy} />
  {#if photo}<Button variant="destructive" size="sm" disabled={busy} onclick={remove}><ImageOff /> Foto löschen</Button>{/if}
</div>
