<script lang="ts">
  import * as Empty from '$lib/components/ui/empty'
  import type { Component, Snippet } from 'svelte'

  let { icon: Icon, title, text = '', children }: { icon: Component; title: string; text?: string; children?: Snippet } = $props()
</script>

<Empty.Root class="panel py-10">
  <Empty.Header>
    <Empty.Media variant="icon"><Icon /></Empty.Media>
    <Empty.Title>{title}</Empty.Title>
    {#if text}<Empty.Description>{text}</Empty.Description>{/if}
  </Empty.Header>
  {#if children}<Empty.Content>{@render children()}</Empty.Content>{/if}
</Empty.Root>
