<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import QrCode from '@lucide/svelte/icons/qr-code'
  import Nothing from '../parts/Nothing.svelte'
  import { api, go } from '../lib.svelte'

  let { code }: { code: string } = $props()
  let problem = $state('')

  $effect(() => {
    api<{ type: string; id: number }>('GET', '/codes/' + encodeURIComponent(code)).then(
      (t) => go((t.type === 'item' ? '/artikel/' : '/orte/') + t.id, true),
      (e) => (problem = e.message),
    )
  })
</script>

{#if problem}
  <Nothing icon={QrCode} title="Code {code}" text={problem}><Button href="/">Zur Startseite</Button></Nothing>
{/if}
