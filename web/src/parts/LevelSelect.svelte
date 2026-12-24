<script lang="ts">
  import * as Select from '$lib/components/ui/native-select'
  import { levels } from '../lib.svelte'
  import Labelled from './Labelled.svelte'

  let { value = $bindable() }: { value: number } = $props()
</script>

<Labelled label="Füllstand">
  {#snippet children(id)}
    <Select.Root {id} class="w-full" bind:value>
      <Select.Option value={2}>{levels[2]}</Select.Option>
      <Select.Option value={1}>{levels[1]}</Select.Option>
    </Select.Root>
  {/snippet}
</Labelled>
