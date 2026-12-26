<script lang="ts">
  import * as Breadcrumb from '$lib/components/ui/breadcrumb'
  import { Button } from '$lib/components/ui/button'
  import ArrowRightLeft from '@lucide/svelte/icons/arrow-right-left'
  import ClipboardCheck from '@lucide/svelte/icons/clipboard-check'
  import PackageOpen from '@lucide/svelte/icons/package-open'
  import PackagePlus from '@lucide/svelte/icons/package-plus'
  import Plus from '@lucide/svelte/icons/plus'
  import Printer from '@lucide/svelte/icons/printer'
  import Tag from '@lucide/svelte/icons/tag'
  import Head from '../parts/Head.svelte'
  import Low from '../parts/Low.svelte'
  import More from '../parts/More.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import { api, ask, attempt, go, loadPlaces, type LocationDetail } from '../lib.svelte'
  import MoveSheet from '../parts/MoveSheet.svelte'
  import Photo from '../parts/Photo.svelte'
  import Stepper from '../parts/Stepper.svelte'
  import TagLine from '../parts/TagLine.svelte'
  import TagSheet from '../parts/TagSheet.svelte'
  import Thumb from '../parts/Thumb.svelte'

  let { id }: { id: number } = $props()
  let place = $state<LocationDetail | null>(null)
  let tagging = $state(false)
  let moving = $state(false)
  const load = async () => {
    place = await api('GET', `/locations/${id}`)
    await loadPlaces()
  }
  $effect(() => { attempt(load) })

  const remove = async () =>
    (await ask({ title: `„${place!.name}“ löschen?`, action: 'Löschen', danger: true })) &&
    attempt(async () => {
      await api('DELETE', `/locations/${id}`)
      go(place!.parent_id ? `/orte/${place!.parent_id}` : '/orte', true)
    }, 'Ort gelöscht')
</script>

{#if place}
  <Breadcrumb.Root class="mb-2" aria-label="Pfad">
    <Breadcrumb.List>
      <Breadcrumb.Item><Breadcrumb.Link href="/orte">Orte</Breadcrumb.Link></Breadcrumb.Item>
      {#each place.path.slice(0, -1) as p (p.id)}
        <Breadcrumb.Separator />
        <Breadcrumb.Item><Breadcrumb.Link href="/orte/{p.id}">{p.name}</Breadcrumb.Link></Breadcrumb.Item>
      {/each}
    </Breadcrumb.List>
  </Breadcrumb.Root>
  <Head title={place.name}>
    <Button href="/artikel/neu?ort={id}"><Plus /> Etwas hineinlegen</Button>
    <Button variant="secondary" href="/scannen/einkauf?ort={id}"><PackagePlus /> Einkauf</Button>
    <Button variant="secondary" href="/orte/{id}/inventar"><ClipboardCheck /> Inventar</Button>
    <More edit="/orte/{id}/bearbeiten" {remove} />
  </Head>

  <div class="grid items-start gap-8 @3xl:grid-cols-[minmax(0,5fr)_minmax(0,3fr)]">
    <div class="min-w-0">
      <div class="mb-1 flex flex-wrap items-center justify-between gap-x-2">
        <h2 class="section-title">Inhalt</h2>
        {#if place.contents.length}
          <div class="-mx-2 flex flex-wrap">
            <Button variant="ghost" size="sm" onclick={() => (moving = true)}><ArrowRightLeft /> Umlagern</Button>
            <Button variant="ghost" size="sm" onclick={() => (tagging = true)}><Tag /> Schlagwörter</Button>
            <Button variant="ghost" size="sm" href="/etiketten?liste={id}"><Printer /> Etiketten</Button>
          </div>
        {/if}
      </div>
      {#if place.contents.length}
        <Rows>
          {#each place.contents as c (c.id)}
            <Row>
              <Thumb photo={c.photo} />
              <!-- The name keeps the full width as long as the row is narrow. -->
              <div class="flex min-w-0 flex-1 flex-col gap-2 @2xl:flex-row @2xl:items-center @2xl:justify-between">
                <div class="min-w-0">
                  <div class="flex flex-wrap items-center gap-x-2 gap-y-1">
                    <a class="font-medium wrap-anywhere hover:underline" href="/artikel/{c.id}">{c.name}</a>
                    {#if c.low}<Low />{/if}
                  </div>
                  <TagLine tags={c.tags} />
                </div>
                <div class="flex shrink-0"><Stepper item={c} place={id} qty={c.qty} changed={load} /></div>
              </div>
            </Row>
          {/each}
        </Rows>
      {:else}
        <Nothing icon={PackageOpen} title="Hier liegt direkt nichts" />
      {/if}

      <h2 class="section-title">Orte darin</h2>
      {#if place.children.length}
        <Rows class="mb-3">
          {#each place.children as c (c.id)}
            <Row class="hover:bg-muted/50">
              <Thumb photo={c.photo} place />
              <a class="min-w-0 flex-1 font-medium wrap-anywhere after:absolute after:inset-0" href="/orte/{c.id}">{c.name}</a>
              {#if c.items}<span class="quiet">{c.items} Artikel</span>{/if}
            </Row>
          {/each}
        </Rows>
      {/if}
      <Button variant="secondary" href="/orte/neu?in={id}"><Plus /> Ort darin anlegen</Button>
    </div>

    <aside class="min-w-0">
      <h2 class="section-title">Über diesen Ort</h2>
      <div class="panel grid gap-4 p-4">
        {#if place.notes}<p class="text-sm whitespace-pre-wrap wrap-anywhere">{place.notes}</p>{/if}
        <div><Photo url="/locations/{id}/photo" photo={place.photo} name={place.name} changed={load} /></div>
        <div class="flex flex-wrap items-center justify-between gap-2 border-t pt-4">
          <span class="quiet">Kurzcode <span class="code font-mono tracking-widest text-foreground">{place.code}</span></span>
          <Button variant="secondary" size="sm" href="/etiketten?codes={place.code}"><Printer /> Etikett drucken</Button>
        </div>
      </div>
    </aside>
  </div>
  <MoveSheet bind:open={moving} {place} changed={load} />
  <TagSheet bind:open={tagging} items={place.contents} all changed={load} />
{/if}
