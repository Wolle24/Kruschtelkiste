<script lang="ts">
  let { photo }: { photo: string } = $props()
</script>

{#if photo}<img src="/api/photos/{photo}" alt="" loading="lazy" />{/if}

<style>
  img { width: 3rem; height: 3rem; object-fit: cover; border-radius: .5rem; flex: none; }
</style>
