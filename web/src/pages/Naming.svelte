<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import CircleCheck from '@lucide/svelte/icons/circle-check'
  import Search from '@lucide/svelte/icons/search'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import { amount, api, attempt, pathText, type ItemWithPlaces } from '../lib.svelte'

  let items = $state<ItemWithPlaces[] | null>(null)
  let busy = $state(false)
  const load = async () => { items = await api('GET', '/items?unnamed=1') }
  attempt(load)

  async function lookUp(item: ItemWithPlaces) {
    busy = true
    await attempt(async () => {
      await api('POST', `/items/${item.id}/lookup`)
      await load()
    }, 'Gefunden')
    busy = false
  }
</script>

<div class="max-w-3xl">
  <Head title="Noch zu benennen" />
  {#if items?.length}
    <Rows>
      {#each items as i (i.id)}
        <Row class="items-start!">
          {#if i.photo}<img src="/api/photos/{i.photo}" alt="Foto des Artikels" class="size-24 shrink-0 rounded-xl object-cover" />{/if}
          <div class="grid min-w-0 flex-1 gap-2">
            <div>
              <div class="font-medium">{i.barcodes[0] ? `Barcode ${i.barcodes[0]}` : 'Ohne Barcode'}</div>
              {#each i.places as p}<div class="quiet">{pathText(p.path)}: {amount(i, p.qty)}</div>{:else}<div class="quiet">Liegt gerade nirgends</div>{/each}
            </div>
            <div class="flex flex-wrap gap-2">
              <Button size="sm" href="/artikel/{i.id}/bearbeiten">Benennen</Button>
              {#if i.barcodes.length}<Button size="sm" variant="secondary" disabled={busy} onclick={() => lookUp(i)}><Search /> Noch einmal nachschlagen</Button>{/if}
            </div>
          </div>
        </Row>
      {/each}
    </Rows>
  {:else if items}
    <Nothing icon={CircleCheck} title="Alles hat einen Namen"><Button href="/scannen/einkauf">Einkauf einbuchen</Button></Nothing>
  {/if}
</div>
