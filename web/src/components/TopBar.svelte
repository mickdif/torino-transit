<script lang="ts">
  import type { Dataset, Stop } from '../lib/gtfs';
  import { cleanStopName, matchRank, searchLines, type LineGroup } from '../lib/lines';
  import Icon from './Icon.svelte';
  import LineBadge from './LineBadge.svelte';

  let {
    data,
    groups,
    menuExpanded,
    ontogglemenu,
    online,
    onstop,
  }: {
    data: Dataset | null;
    groups: LineGroup[];
    menuExpanded: boolean;
    ontogglemenu: () => void;
    online: (group: LineGroup) => void;
    onstop: (stop: Stop) => void;
  } = $props();

  let query = $state('');
  const lineResults = $derived(searchLines(groups, query));
  const stopResults = $derived.by(() => {
    const q = query.trim().toLowerCase();
    if (!data || q === '') return [];
    // Prima il codice palina o il nome esatto, poi chi inizia così, poi chi lo contiene.
    const rank = (s: Stop) => Math.min(matchRank(s.code ?? '', q), matchRank(cleanStopName(s.name), q));
    return data.stops
      .map((stop) => ({ stop, rank: rank(stop) }))
      .filter((match) => match.rank < 3)
      .sort((a, b) => a.rank - b.rank)
      .slice(0, 15)
      .map((match) => match.stop);
  });

  function pick(action: () => void) {
    query = '';
    (document.activeElement as HTMLElement | null)?.blur();
    action();
  }
</script>

<header>
  <button
    type="button"
    class="icon-button"
    onclick={ontogglemenu}
    aria-label={menuExpanded ? 'Comprimi i pulsanti' : 'Mostra la descrizione dei pulsanti e altre impostazioni'}
    aria-expanded={menuExpanded}
  >
    <Icon name={menuExpanded ? 'close' : 'menu'} />
  </button>

  <div class="field">
    <Icon name="search" />
    <input type="search" placeholder="Cerca linea o fermata" aria-label="Cerca linea o fermata" bind:value={query} disabled={!data} />
    {#if query !== ''}
      <button type="button" class="icon-button" onclick={() => (query = '')} aria-label="Cancella ricerca">
        <Icon name="close" />
      </button>
    {/if}
  </div>

  {#if query.trim() !== ''}
    <div class="results">
      {#if lineResults.length === 0 && stopResults.length === 0}
        <p>Nessun risultato</p>
      {/if}
      {#each lineResults as group (group.shortName)}
        <button type="button" class="result" onclick={() => pick(() => online(group))}>
          <LineBadge route={data?.routes[group.routeIds[0]]} label={group.shortName} />
          <span>{group.longName ? `${group.shortName} - ${group.longName}` : group.shortName}</span>
        </button>
      {/each}
      {#each stopResults as stop (stop.id)}
        <button type="button" class="result" onclick={() => pick(() => onstop(stop))}>
          <span class="pin"><Icon name="place" /></span>
          <span>
            {cleanStopName(stop.name)}
            {#if stop.code}<small>Fermata {stop.code}</small>{/if}
          </span>
        </button>
      {/each}
    </div>
  {/if}
</header>

<style>
  header {
    position: relative;
    z-index: 5;
    display: flex;
    align-items: center;
    gap: 8px;
    padding: calc(8px + env(safe-area-inset-top)) 12px 8px 8px;
    background: var(--surface);
  }
  .field {
    flex: 1;
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 0;
    height: 44px;
    padding: 0 4px 0 12px;
    border-radius: 24px;
    background: var(--surface-highest);
  }
  input {
    flex: 1;
    min-width: 0;
    border: none;
    outline: none;
    background: transparent;
    font-size: 1rem;
  }
  input::-webkit-search-cancel-button {
    display: none;
  }
  .results {
    position: absolute;
    top: calc(100% + 8px);
    left: 12px;
    right: 12px;
    max-width: 616px;
    max-height: min(320px, 50dvh);
    overflow-y: auto;
    border-radius: 12px;
    background: var(--surface);
    box-shadow: var(--shadow);
  }
  p {
    margin: 0;
    padding: 16px;
  }
  .result {
    display: flex;
    align-items: center;
    gap: 16px;
    width: 100%;
    padding: 10px 16px;
    border: none;
    background: none;
    text-align: left;
    cursor: pointer;
  }
  .result:hover {
    background: var(--surface-highest);
  }
  .pin {
    display: inline-flex;
    justify-content: center;
    width: 36px;
    flex-shrink: 0;
    color: var(--on-surface-variant);
  }
  small {
    display: block;
    color: var(--on-surface-variant);
  }
</style>
