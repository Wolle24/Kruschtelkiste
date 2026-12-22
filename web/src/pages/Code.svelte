<script lang="ts">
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
  <h1>Code <span class="code">{code}</span></h1>
  <p>{problem}</p>
  <a href="/">Zur Suche</a>
{/if}
