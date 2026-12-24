<script lang="ts">
  import type { Snippet } from 'svelte'

  let { title, children }: { title: string; children?: Snippet } = $props()
</script>

<header class="mb-6 flex flex-wrap items-center gap-x-4 gap-y-3">
  <h1 class="min-w-0 flex-1 basis-60 text-2xl font-bold tracking-tight wrap-anywhere md:text-3xl">{title}</h1>
  {#if children}<div class="flex flex-wrap items-center gap-2">{@render children()}</div>{/if}
</header>
