<script lang="ts">
  import Archive from '@lucide/svelte/icons/archive'
  import Package from '@lucide/svelte/icons/package'

  let { photo, place = false }: { photo: string; place?: boolean } = $props()
</script>

<span class="tile">
  {#if photo}<img src="/api/photos/{photo}" alt="" loading="lazy" class="size-full object-cover" />
  {:else if place}<Archive class="size-5" />
  {:else}<Package class="size-5" />{/if}
</span>
