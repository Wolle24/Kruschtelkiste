<script lang="ts">
  import { amount, api, attempt, say, type LocationDetail } from '../lib.svelte'
  import ItemChoice from './ItemChoice.svelte'
  import PlaceScan from './PlaceScan.svelte'
  import Sheet from './Sheet.svelte'

  /** Moves several items at once out of a place. Every item starts out chosen. */
  let { open = $bindable(), place, changed }: { open: boolean; place: LocationDetail; changed: () => unknown } = $props()

  let chosen = $state<number[]>([])
  let to = $state<number | null>(null)
  let busy = $state(false)

  // Starts afresh each time it opens.
  let was = false
  $effect.pre(() => {
    if (open && !was) {
      chosen = place.contents.map((c) => c.id)
      to = null
    }
    was = open
  })

  async function submit() {
    if (!to) return say('Bitte den neuen Ort wählen.', true)
    if (!chosen.length) return say('Bitte mindestens einen Artikel auswählen.', true)
    busy = true
    if (await attempt(async () => {
      await api('POST', `/locations/${place.id}/move`, { items: chosen, to })
      await changed()
    }, `${chosen.length} Artikel umgelagert`)) open = false
    busy = false
  }
</script>

<Sheet bind:open title="Umlagern" text="Aus {place.name}" action="Umlagern" {busy} {submit}>
  <PlaceScan bind:value={to} label="Neuer Ort" />
  <ItemChoice bind:chosen items={place.contents} detail={(c) => amount(c, c.qty)} />
</Sheet>
