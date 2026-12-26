<script lang="ts">
  import * as InputGroup from '$lib/components/ui/input-group'
  import QrCode from '@lucide/svelte/icons/qr-code'
  import { api, app, attempt, say, shortCode } from '../lib.svelte'
  import PlaceSelect from './PlaceSelect.svelte'
  import ScanCamera from './ScanCamera.svelte'

  /** Chooses a place from the list or by its label: with the camera, a hand scanner or the short code. */
  let { value = $bindable(), label }: { value: number | null; label: string } = $props()

  let text = $state('')
  let camera = $state(false)

  const scan = (scanned: string) =>
    attempt(async () => {
      const code = shortCode(scanned.trim())
      if (!code) throw new Error('Das ist kein Etikett eines Ortes.')
      const target = await api<{ type: string; id: number }>('GET', '/codes/' + code)
      if (target.type !== 'location') throw new Error('Das Etikett gehört zu einem Artikel, nicht zu einem Ort.')
      value = target.id
      camera = false
      say(`Ort: ${app.places?.find((p) => p.id === target.id)?.name ?? 'gewählt'}`)
    })

  // Enter, which a hand scanner sends as well, must not submit the form around it.
  function key(e: KeyboardEvent) {
    if (e.key !== 'Enter') return
    e.preventDefault()
    if (text.trim()) scan(text)
    text = ''
  }
</script>

<div class="grid gap-3">
  <PlaceSelect bind:value {label} />
  <InputGroup.Root>
    <InputGroup.Addon><QrCode /></InputGroup.Addon>
    <InputGroup.Input aria-label="Etikett des Ortes" placeholder="Etikett scannen oder Kurzcode, dann Enter" autocomplete="off"
      autocapitalize="characters" enterkeyhint="done" bind:value={text} onkeydown={key} />
  </InputGroup.Root>
  <ScanCamera bind:on={camera} found={scan} />
</div>
