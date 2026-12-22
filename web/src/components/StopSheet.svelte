<script lang="ts">
  import { onMount } from 'svelte';
  import { loadJson } from '../lib/data';
  import {
    groupByLine,
    isPast,
    lineSummary,
    minutesUntilLabel,
    pickDisplayRows,
    torinoSecondsOfDay,
  } from '../lib/departures';
  import { departuresToday, torinoDay, type Dataset, type Departure, type Stop, type TodayDeparture } from '../lib/gtfs';
  import { badgeColors, cleanStopName, compareShortName } from '../lib/lines';
  import BottomSheet from './BottomSheet.svelte';
  import { isMetroOnly, stationName } from '../lib/metro';
  import Icon from './Icon.svelte';
  import MetroBoard from './MetroBoard.svelte';

  let {
    stop,
    data,
    onviewline,
    onclose,
  }: {
    stop: Stop;
    data: Dataset;
    onviewline: (shortName: string) => void;
    onclose: () => void;
  } = $props();

  // "Adesso" è fissato all'apertura, come in Flutter.
  const now = new Date();
  const nowSeconds = torinoSecondsOfDay(now);

  let departures = $state<TodayDeparture[]>([]);
  let loading = $state(true);
  // Valorizzato solo per le stazioni servite esclusivamente dalla metro.
  let metroDepartures = $state.raw<Departure[] | null>(null);
  let error = $state<string | null>(null);
  let chronological = $state(false);
  let chronoShown = $state(15);
  // Linee espanse nella vista per linea, con quante corse mostrano (assente = chiusa).
  let openLines = $state<Record<string, number>>({});
  const groups = $derived([...groupByLine(departures)].sort(([a], [b]) => compareShortName(a, b)));
  const title = $derived(`${cleanStopName(stop.name)}${stop.code ? ` · ${stop.code}` : ''}`);

  onMount(async () => {
    try {
      const file = await loadJson<{ departures: Departure[] }>(`stops/${stop.id}.json`);
      const { ymd, weekdayIndex } = torinoDay(now);
      if (isMetroOnly(file.departures, data)) metroDepartures = file.departures;
      else departures = departuresToday(file.departures, data, ymd, weekdayIndex);
    } catch (e) {
      error = e instanceof Error ? e.message : String(e);
    } finally {
      loading = false;
    }
  });

  function toggleLine(short: string) {
    if (openLines[short] !== undefined) delete openLines[short];
    else openLines[short] = 3;
  }
</script>

<BottomSheet label="Fermata" {onclose}>
  {#snippet header()}
    <div class="sheet-head">
      {#if metroDepartures}
        <h2><span class="metro">M1</span> {stationName(stop.name)}</h2>
      {:else}
        <h2>{title}</h2>
      {/if}
      <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
    </div>
  {/snippet}

  {#if !metroDepartures}
    <div class="choices views" role="group" aria-label="Vista partenze">
      <button type="button" class:active={!chronological} onclick={() => (chronological = false)}>Per linea</button>
      <button type="button" class:active={chronological} onclick={() => (chronological = true)}>Cronologico</button>
    </div>
  {/if}
  {#if loading}
    <p class="empty">Caricamento…</p>
  {:else if error}
    <p class="empty">Orari non disponibili: {error}. Chiudi la scheda e riprova.</p>
  {:else if metroDepartures}
    <MetroBoard departures={metroDepartures} {data} stopName={stop.name} />
  {:else if departures.length === 0}
    <p class="empty">Nessuna partenza programmata oggi.</p>
  {:else if chronological}
    {#each departures.slice(0, chronoShown) as d, i (i)}
      {@render departureRow(d, true)}
    {/each}
    {#if chronoShown < departures.length}
      <button
        type="button"
        class="more"
        onclick={() => (chronoShown = Math.min(chronoShown + 10, departures.length))}
      >
        Mostra altre corse
      </button>
    {/if}
  {:else}
    {#each groups as [short, rows] (short)}
      {@const summary = lineSummary(rows, nowSeconds)}
      {@const shown = openLines[short]}
      {@const colors = badgeColors(rows[0].route)}
      <div class="line-group">
        <div class="line-head">
          <button type="button" class="line-toggle" onclick={() => toggleLine(short)} aria-expanded={shown !== undefined}>
            <span class="badge small" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
              {short}
            </span>
            <span class="line-text">
              <span class="line-title">{summary.headsign ? `${short} → ${summary.headsign}` : short}</span>
              <span class="eta">{summary.phrase}</span>
            </span>
          </button>
          <button type="button" class="view-line" onclick={() => onviewline(short)} title="Vedi linea sulla mappa" aria-label={`Vedi linea ${short} sulla mappa`}>
            <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
              <path fill="currentColor" d="M20.5 3l-.16.03L15 5.1 9 3 3.36 4.9c-.21.07-.36.25-.36.48V20.5c0 .28.22.5.5.5l.16-.03L9 18.9l6 2.1 5.64-1.9c.21-.07.36-.25.36-.48V3.5c0-.28-.22-.5-.5-.5zM15 19l-6-2.11V5l6 2.11V19z" />
            </svg>
          </button>
        </div>
        {#if shown !== undefined}
          {#each shown >= rows.length ? rows : pickDisplayRows(rows, nowSeconds, shown) as d, i (i)}
            {@render departureRow(d, false)}
          {/each}
          {#if shown < rows.length}
            <button type="button" class="more" onclick={() => (openLines[short] = Math.min(shown + 5, rows.length))}>
              Mostra altre corse
            </button>
          {/if}
        {/if}
      </div>
    {/each}
  {/if}
</BottomSheet>

{#snippet departureRow(d: TodayDeparture, withBadge: boolean)}
  {@const past = isPast(d.seconds, nowSeconds)}
  {@const colors = badgeColors(d.route)}
  <div class="dep" class:past>
    {#if withBadge}
      <span class="badge small" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
        {d.route?.short ?? '?'}
      </span>
    {/if}
    <span class="dep-time">{d.time}</span>
    <span class="dep-when">{past ? 'Corsa passata' : minutesUntilLabel(d.seconds, nowSeconds)}</span>
    <span class="dep-head">{d.headsign ? `→ ${d.headsign}` : ''}</span>
    <svg class="dep-src" viewBox="0 0 24 24" width="14" height="14" aria-label="Orario da programma">
      <path fill="currentColor" d="M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z" />
    </svg>
  </div>
{/snippet}

<style>
  .metro {
    display: inline-block;
    padding: 0 8px;
    border-radius: 6px;
    background: #f44336;
    color: #fff;
    font-weight: 700;
  }
  .views {
    margin-bottom: 12px;
  }
  .empty {
    color: var(--on-surface-variant);
  }
  .line-group {
    border-bottom: 1px solid #f0f0f0;
    padding: 0.2rem 0;
  }
  .line-head {
    display: flex;
    align-items: center;
    gap: 0.4rem;
  }
  .line-toggle {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 0.6rem;
    border: none;
    background: none;
    padding: 0.4rem 0;
    cursor: pointer;
    text-align: left;
    font: inherit;
  }
  .line-text {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }
  .line-title {
    font-weight: 600;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .eta {
    color: var(--primary);
    font-size: 0.8rem;
  }
  .view-line {
    border: none;
    background: none;
    color: #555;
    cursor: pointer;
    padding: 0.4rem;
  }
  .dep {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    padding: 0.35rem 0.2rem 0.35rem 0.6rem;
    font-size: 0.9rem;
    border-bottom: 1px solid #f5f5f5;
  }
  .dep.past {
    color: #9e9e9e;
  }
  .dep-time {
    font-variant-numeric: tabular-nums;
    font-weight: 600;
  }
  .dep.past .dep-time {
    color: #9e9e9e;
  }
  .dep-when {
    color: var(--primary);
    font-size: 0.8rem;
    white-space: nowrap;
  }
  .dep.past .dep-when {
    color: #9e9e9e;
  }
  .dep-head {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .dep-src {
    color: #9e9e9e;
    flex-shrink: 0;
  }
  .more {
    border: none;
    background: none;
    color: var(--primary);
    font-weight: 600;
    padding: 0.4rem 0.6rem;
    cursor: pointer;
  }
</style>
