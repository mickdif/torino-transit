<script lang="ts">
  import type { Dataset, Stop } from '../lib/gtfs';
  import { cleanStopName } from '../lib/lines';
  import { byLine, byStop, etaPill, type NearbyEntry } from '../lib/nearby';
  import BottomSheet from './BottomSheet.svelte';
  import Icon from './Icon.svelte';
  import LineBadge from './LineBadge.svelte';

  let {
    entries,
    data,
    onshow,
    onstop,
    onclose,
  }: {
    entries: NearbyEntry[];
    data: Dataset;
    onshow: (keys: string[]) => void; // disegna sulla mappa e chiude
    onstop: (stop: Stop) => void;
    onclose: () => void;
  } = $props();

  let perStop = $state(false);
  const lines = $derived(byLine(entries));
  const stops = $derived(byStop(entries));
</script>

{#snippet line(entry: NearbyEntry, showStop: boolean)}
  <div class="row">
    <button type="button" class="main" onclick={() => onshow(entry.keys)}>
      <LineBadge route={data.routes[entry.group.routeIds[0]]} label={entry.group.shortName} small />
      <span class="text">
        <span class="title">{entry.headsign ? `${entry.group.shortName} → ${entry.headsign}` : entry.group.shortName}</span>
        {#if showStop}
          <small>{cleanStopName(entry.stop.name)} · {Math.round(entry.distance)}m</small>
        {/if}
      </span>
      <span class="eta">{etaPill(entry.minutes, entry.minutes2)}</span>
    </button>
    {#if showStop}
      <button type="button" class="icon-button" onclick={() => onstop(entry.stop)} title="Vedi fermata" aria-label="Vedi fermata">
        <Icon name="place" size={20} />
      </button>
    {/if}
  </div>
{/snippet}

<BottomSheet label="Linee vicino a te" {onclose}>
  {#snippet header()}
    <div class="sheet-head">
      <h2>Linee vicino a te</h2>
      <span class="actions">
        <button
          type="button"
          class="icon-button"
          onclick={() => onshow(lines.flatMap((e) => e.keys))}
          title="Mostra tutte sulla mappa"
          aria-label="Mostra tutte sulla mappa"
        >
          <Icon name="route" />
        </button>
        <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
      </span>
    </div>
    <div class="choices" role="group" aria-label="Raggruppamento">
      <button type="button" class:active={!perStop} onclick={() => (perStop = false)}>Per linea</button>
      <button type="button" class:active={perStop} onclick={() => (perStop = true)}>Per fermata</button>
    </div>
  {/snippet}

  {#if perStop}
    {#each stops as item (item.stop.id)}
      <section>
        <div class="row">
          <h3>{cleanStopName(item.stop.name)} · {Math.round(item.distance)}m</h3>
          <button type="button" class="icon-button" onclick={() => onstop(item.stop)} title="Vedi fermata" aria-label="Vedi fermata">
            <Icon name="place" size={20} />
          </button>
        </div>
        {#each item.lines as entry (entry.group.shortName)}
          {@render line(entry, false)}
        {/each}
      </section>
    {/each}
  {:else}
    {#each lines as entry (entry.group.shortName)}
      {@render line(entry, true)}
    {/each}
  {/if}
</BottomSheet>

<style>
  .actions {
    display: flex;
    flex-shrink: 0;
  }
  section {
    border-bottom: 1px solid var(--surface-highest);
  }
  h3 {
    flex: 1;
    min-width: 0;
    margin: 4px 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-size: 0.95rem;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 4px;
  }
  .main {
    flex: 1;
    display: flex;
    align-items: center;
    gap: 12px;
    min-width: 0;
    min-height: 48px;
    padding: 4px 0;
    border: none;
    background: none;
    text-align: left;
    cursor: pointer;
  }
  .text {
    flex: 1;
    display: flex;
    flex-direction: column;
    min-width: 0;
  }
  .title,
  small {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  small {
    color: var(--on-surface-variant);
  }
  .eta {
    flex-shrink: 0;
    padding: 4px 8px;
    border-radius: 12px;
    background: var(--primary-container);
    color: var(--on-primary-container);
    font-size: 0.8rem;
    font-weight: 700;
  }
</style>
