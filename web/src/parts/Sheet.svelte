<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import * as Dialog from '$lib/components/ui/dialog'
  import type { Snippet } from 'svelte'

  let { open = $bindable(), title, text = '', action, busy = false, submit, children }:
    { open: boolean; title: string; text?: string; action: string; busy?: boolean; submit: () => unknown; children: Snippet } = $props()

  function send(e: Event) {
    e.preventDefault()
    submit()
  }
</script>

<Dialog.Root bind:open>
  <Dialog.Content>
    <Dialog.Header>
      <Dialog.Title>{title}</Dialog.Title>
      {#if text}<Dialog.Description>{text}</Dialog.Description>{/if}
    </Dialog.Header>
    <form onsubmit={send} class="grid gap-6">
      {@render children()}
      <Dialog.Footer>
        <Button variant="secondary" onclick={() => (open = false)}>Abbrechen</Button>
        <Button type="submit" disabled={busy}>{action}</Button>
      </Dialog.Footer>
    </form>
  </Dialog.Content>
</Dialog.Root>
