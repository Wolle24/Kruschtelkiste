<script lang="ts">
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
  <button type="button" disabled={busy} onclick={() => camera?.click()}>Foto aufnehmen</button>
{/if}
<input type="file" accept="image/*" hidden aria-label="Bild auswählen" bind:this={library} onchange={take} />
<button type="button" disabled={busy} onclick={() => library.click()}>Bild auswählen</button>
