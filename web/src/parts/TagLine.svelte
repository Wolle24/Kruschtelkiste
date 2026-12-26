<script lang="ts">
  import Tag from '@lucide/svelte/icons/tag'

  /** The tags of an item, small below its name in a list. */
  let { tags }: { tags: string[] } = $props()
</script>

{#if tags.length}
  <div class="mt-0.5 flex gap-1.5 text-xs text-muted-foreground">
    <Tag class="mt-0.5 size-3 shrink-0" aria-hidden="true" />
    <span class="min-w-0 wrap-anywhere"><span class="sr-only">Schlagwörter: </span>{tags.join(', ')}</span>
  </div>
{/if}
