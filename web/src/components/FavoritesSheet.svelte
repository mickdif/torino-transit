<script lang="ts">
  import type { Favorites } from '../lib/favorites';
  import type { Dataset, Stop } from '../lib/gtfs';
  import { cleanStopName, type LineGroup } from '../lib/lines';
  import BottomSheet from './BottomSheet.svelte';
  import FavoriteButton from './FavoriteButton.svelte';
  import Icon from './Icon.svelte';
  import LineBadge from './LineBadge.svelte';

  let {
    favorites,
    data,
    groups,
    onstop,
    online,
    ontoggle,
    onclose,
  }: {
    favorites: Favorites;
    data: Dataset;
    groups: LineGroup[];
    onstop: (stop: Stop) => void;
    online: (group: LineGroup) => void;
    ontoggle: (kind: keyof Favorites, id: string) => void;
    onclose: () => void;
  } = $props();

  // Chi non esiste più negli orari resta salvato ma non viene mostrato.
  const stops = $derived(favorites.stops.flatMap((id) => data.stops.find((s) => s.id === id) ?? []));
  const lines = $derived(groups.filter((g) => favorites.lines.includes(g.shortName)));
</script>

<BottomSheet label="Preferiti" {onclose}>
  {#if stops.length === 0 && lines.length === 0}
    <p class="empty">
      Nessun preferito. Tocca la stella negli orari di una fermata, oppure tieni premuta una linea nel menu Linee.
    </p>
  {/if}
  {#if stops.length > 0}
    <h3>Fermate</h3>
    {#each stops as stop (stop.id)}
      <div class="row">
        <button type="button" class="open" onclick={() => onstop(stop)}>
          <span class="pin"><Icon name="place" /></span>
          <span>
            {cleanStopName(stop.name)}
            {#if stop.code}<small>Fermata {stop.code}</small>{/if}
          </span>
        </button>
        <FavoriteButton active ontoggle={() => ontoggle('stops', stop.id)} />
      </div>
    {/each}
  {/if}
  {#if lines.length > 0}
    <h3>Linee</h3>
    {#each lines as group (group.shortName)}
      <div class="row">
        <button type="button" class="open" onclick={() => online(group)}>
          <LineBadge route={data.routes[group.routeIds[0]]} label={group.shortName} />
          <span>{group.longName || group.shortName}</span>
        </button>
        <FavoriteButton active ontoggle={() => ontoggle('lines', group.shortName)} />
      </div>
    {/each}
  {/if}
</BottomSheet>

<style>
  h3 {
    margin: 12px 0 4px;
    font-size: 0.8rem;
    color: var(--on-surface-variant);
  }
  .row {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .open {
    flex: 1;
    display: flex;
    align-items: center;
    gap: 16px;
    min-width: 0;
    padding: 10px 0;
    border: none;
    background: none;
    text-align: left;
    cursor: pointer;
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
