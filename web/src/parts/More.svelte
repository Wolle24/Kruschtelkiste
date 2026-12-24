<script lang="ts">
  import { buttonVariants } from '$lib/components/ui/button'
  import * as Menu from '$lib/components/ui/dropdown-menu'
  import Ellipsis from '@lucide/svelte/icons/ellipsis'
  import Pencil from '@lucide/svelte/icons/pencil'
  import Trash from '@lucide/svelte/icons/trash-2'
  import { go } from '../lib.svelte'

  let { edit, remove }: { edit: string; remove: () => unknown } = $props()
</script>

<Menu.Root>
  <Menu.Trigger aria-label="Weitere Aktionen" data-slot="button" data-square class={buttonVariants({ variant: 'secondary', size: 'icon' })}><Ellipsis /></Menu.Trigger>
  <Menu.Content align="end">
    <Menu.Item onSelect={() => go(edit)}><Pencil /> Bearbeiten</Menu.Item>
    <Menu.Item variant="destructive" onSelect={() => remove()}><Trash /> Löschen</Menu.Item>
  </Menu.Content>
</Menu.Root>
