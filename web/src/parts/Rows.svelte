<script lang="ts">
  import type { Snippet } from 'svelte'

  let { children, class: extra = '' }: { children: Snippet; class?: string } = $props()
</script>

<ul class={['panel divide-y overflow-hidden', extra]}>{@render children()}</ul>
