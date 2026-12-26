<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import PhotoPick from './PhotoPick.svelte'

  // For something that is not saved yet; the form uploads the photo afterwards.
  let { photo = $bindable(), busy = false }: { photo: File | null; busy?: boolean } = $props()
  const preview = $derived(photo && URL.createObjectURL(photo))
  $effect(() => {
    const old = preview
    return () => { if (old) URL.revokeObjectURL(old) }
  })
</script>

<div>
  <div class="mb-3 text-sm font-medium">Foto</div>
  {#if preview}<img class="mb-3 max-h-72 w-full rounded-2xl object-cover" src={preview} alt="Gewähltes Foto" />{/if}
  <div class="flex flex-wrap gap-2">
    <PhotoPick picked={(file) => (photo = file)} {busy} />
    {#if photo}<Button variant="ghost" size="sm" disabled={busy} onclick={() => (photo = null)}>Entfernen</Button>{/if}
  </div>
</div>
