<script lang="ts">
  import * as Field from '$lib/components/ui/field'
  import type { Snippet } from 'svelte'

  let { label, hint = '', children }: { label: string; hint?: string; children: Snippet<[string]> } = $props()
  const id = $props.id()
</script>

<Field.Field>
  <Field.Label for={id}>{label}</Field.Label>
  {@render children(id)}
  {#if hint}<Field.Description>{hint}</Field.Description>{/if}
</Field.Field>
