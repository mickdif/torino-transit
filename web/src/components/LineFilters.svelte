<script lang="ts">
  import type { FilterState } from '../lib/filters';
  import BottomSheet from './BottomSheet.svelte';
  import Icon from './Icon.svelte';

  let {
    filters,
    agencyIds,
    onchange,
    onclose,
  }: {
    filters: FilterState;
    agencyIds: string[];
    onchange: (next: FilterState) => void;
    onclose: () => void;
  } = $props();

  const AGENCY_LABELS: Record<string, string> = { U: 'Urbano', E: 'Extraurbano', F: 'Ferroviario', T: 'Turistico' };
  const change = (patch: Partial<FilterState>) => onchange({ ...filters, ...patch });
  const pickedLabel = $derived(filters.pickedDate.split('-').reverse().join('/'));
</script>

<BottomSheet label="Filtri" {onclose}>
  {#snippet header()}
    <div class="sheet-head">
      <h2>Filtri</h2>
      <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
    </div>
  {/snippet}

  <label class="field">
    Agenzia
    <select value={filters.agency} onchange={(e) => change({ agency: e.currentTarget.value })}>
      <option value="ALL">Tutte</option>
      {#each agencyIds as id (id)}
        <option value={id}>{AGENCY_LABELS[id] ?? id}</option>
      {/each}
    </select>
  </label>
  <label class="switch">
    <span>Solo linee notturne</span>
    <input type="checkbox" role="switch" checked={filters.nightOnly} onchange={(e) => change({ nightOnly: e.currentTarget.checked })} />
  </label>
  <label class="switch" class:disabled={filters.dateMode !== 'today'}>
    <span>
      Solo linee in servizio ora
      {#if filters.dateMode !== 'today'}<small>Disponibile solo col filtro "Attive oggi"</small>{/if}
    </span>
    <input
      type="checkbox"
      role="switch"
      checked={filters.runningNow}
      disabled={filters.dateMode !== 'today'}
      onchange={(e) => change({ runningNow: e.currentTarget.checked })}
    />
  </label>
  <h3>Data</h3>
  <div class="choices" role="group" aria-label="Data">
    <button type="button" class:active={filters.dateMode === 'today'} onclick={() => change({ dateMode: 'today' })}>
      Attive oggi
    </button>
    <button type="button" class:active={filters.dateMode === 'all'} onclick={() => change({ dateMode: 'all' })}>
      Tutte le varianti
    </button>
    <button type="button" class:active={filters.dateMode === 'date'} onclick={() => change({ dateMode: 'date' })}>
      {filters.dateMode === 'date' ? pickedLabel : 'Scegli data...'}
    </button>
  </div>
  {#if filters.dateMode === 'date'}
    <input
      class="date"
      type="date"
      aria-label="Data scelta"
      value={filters.pickedDate}
      onchange={(e) => e.currentTarget.value && change({ pickedDate: e.currentTarget.value })}
    />
  {/if}
</BottomSheet>

<style>
  .field {
    display: flex;
    flex-direction: column;
    gap: 4px;
    font-size: 0.8rem;
    color: var(--on-surface-variant);
  }
  select,
  .date {
    padding: 8px 12px;
    border: 1px solid var(--outline);
    border-radius: 4px;
    background: var(--surface);
    color: var(--on-surface);
    font-size: 1rem;
  }
  .date {
    margin-top: 12px;
  }
  .switch {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: 16px;
    min-height: 56px;
    cursor: pointer;
  }
  .switch.disabled {
    opacity: 0.5;
    cursor: default;
  }
  .switch input {
    width: 20px;
    height: 20px;
    accent-color: var(--primary);
  }
  small {
    display: block;
    font-size: 0.8rem;
  }
  h3 {
    margin: 12px 0 8px;
    font-size: 0.9rem;
    font-weight: 500;
  }
</style>
