<script lang="ts">
  import * as Field from '$lib/components/ui/field'
  import { Switch } from '$lib/components/ui/switch'

  let { checked = $bindable(), label, hint = '' }: { checked: boolean; label: string; hint?: string } = $props()
  const id = $props.id()
</script>

<Field.Field orientation="horizontal">
  <Field.Content>
    <Field.Label for={id}>{label}</Field.Label>
    {#if hint}<Field.Description>{hint}</Field.Description>{/if}
  </Field.Content>
  <Switch {id} bind:checked />
</Field.Field>
