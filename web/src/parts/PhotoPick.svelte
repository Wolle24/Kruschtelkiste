<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import Camera from '@lucide/svelte/icons/camera'
  import ImagePlus from '@lucide/svelte/icons/image-plus'

  let { picked, busy = false }: { picked: (file: File) => unknown; busy?: boolean } = $props()
  let camera = $state<HTMLInputElement>()
  let library: HTMLInputElement
  // On a computer the browser ignores "capture", so the button would only open the file dialog twice.
  const touch = matchMedia('(pointer: coarse)').matches

  function take(e: Event & { currentTarget: HTMLInputElement }) {
    const file = e.currentTarget.files?.[0]
    if (file) picked(file)
    e.currentTarget.value = ''
  }
</script>

{#if touch}
  <input type="file" accept="image/*" capture="environment" hidden aria-label="Foto aufnehmen" bind:this={camera} onchange={take} />
  <Button variant="secondary" size="sm" disabled={busy} onclick={() => camera?.click()}><Camera /> Foto aufnehmen</Button>
{/if}
<input type="file" accept="image/*" hidden aria-label="Bild auswählen" bind:this={library} onchange={take} />
<Button variant="secondary" size="sm" disabled={busy} onclick={() => library.click()}><ImagePlus /> Bild auswählen</Button>
