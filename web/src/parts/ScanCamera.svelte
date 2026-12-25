<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import Camera from '@lucide/svelte/icons/camera'
  import { say } from '../lib.svelte'

  /** Reads barcodes with the camera, in browsers that can do so by themselves. */
  let { on = $bindable(), found }: { on: boolean; found: (code: string) => void } = $props()

  type Detector = { detect: (from: HTMLVideoElement) => Promise<{ rawValue: string }[]> }
  const Reader = (window as { BarcodeDetector?: new (options: { formats: string[] }) => Detector }).BarcodeDetector
  const able = Reader && navigator.mediaDevices

  let video = $state<HTMLVideoElement>()

  $effect(() => {
    if (!on || !video || !Reader) return
    const screen = video
    let stopped = false
    let stream: MediaStream | undefined
    // A barcode counts again only after it was out of sight for a moment.
    const seen = new Map<string, number>()
    const run = async () => {
      try {
        stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment', width: { ideal: 1280 } } })
        if (stopped) return stream.getTracks().forEach((t) => t.stop())
        screen.srcObject = stream
        await screen.play()
        const reader = new Reader({ formats: ['ean_13', 'ean_8', 'upc_a', 'qr_code'] })
        while (!stopped) {
          for (const { rawValue } of await reader.detect(screen).catch(() => [])) {
            const last = seen.get(rawValue) ?? -Infinity
            seen.set(rawValue, performance.now())
            if (performance.now() - last > 1500) {
              navigator.vibrate?.(60)
              found(rawValue)
            }
          }
          await new Promise((next) => setTimeout(next, 150))
        }
      } catch {
        if (stopped) return
        on = false
        say('Die Kamera lässt sich nicht öffnen.', true)
      }
    }
    run()
    return () => {
      stopped = true
      stream?.getTracks().forEach((t) => t.stop())
    }
  })
</script>

{#if able}
  <div>
    {#if on}<video bind:this={video} class="mb-3 max-h-72 w-full rounded-2xl bg-black object-cover" muted playsinline aria-label="Bild der Kamera"></video>{/if}
    <Button variant="secondary" size="sm" onclick={() => (on = !on)}><Camera /> {on ? 'Kamera ausschalten' : 'Mit der Kamera scannen'}</Button>
  </div>
{/if}
