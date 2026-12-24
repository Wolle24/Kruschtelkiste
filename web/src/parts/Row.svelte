<script lang="ts">
  import type { Snippet } from 'svelte'

  let { children, class: extra = '' }: { children: Snippet; class?: string } = $props()
</script>

<li class={['relative flex min-h-14 items-center gap-3 px-4 py-2.5', extra]}>{@render children()}</li>
