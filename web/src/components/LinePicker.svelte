<script module lang="ts">
  import type { Route } from '../lib/gtfs';
  import type { LineGroup, Variant } from '../lib/lines';

  export interface PickerLine {
    group: LineGroup;
    route: Route;
    variants: Variant[];
  }
</script>

<script lang="ts">
  import { badgeColors, selectionState } from '../lib/lines';
  import BottomSheet from './BottomSheet.svelte';
  import Icon from './Icon.svelte';
  import LineBadge from './LineBadge.svelte';

  let {
    lines,
    chips,
    selected,
    filtersChanged,
    onclose,
    onfilters,
    onset,
    onclear,
    onvariants,
  }: {
    lines: PickerLine[]; // linee con almeno una variante che passa i filtri
    chips: PickerLine[]; // linee selezionate, indipendentemente dai filtri
    selected: ReadonlySet<string>;
    filtersChanged: boolean;
    onclose: () => void;
    onfilters: () => void;
    onset: (keys: string[], select: boolean) => void;
    onclear: () => void;
    onvariants: (group: LineGroup) => void;
  } = $props();

  let searching = $state(false);
  let query = $state('');

  const visible = $derived.by(() => {
    const q = query.trim().toLowerCase();
    if (!q) return lines;
    return lines.filter((l) => l.group.shortName.toLowerCase().includes(q) || l.group.longName.toLowerCase().includes(q));
  });
  const allKeys = $derived(lines.flatMap((l) => l.variants.map((v) => v.key)));
  const allSelected = $derived(selectionState(allKeys, selected) === 'all');

  // Pressione lunga (o tasto destro) = scelta delle direzioni.
  let timer: ReturnType<typeof setTimeout> | undefined;
  let longPressed = false;
  let start = { x: 0, y: 0 };

  function press(event: PointerEvent, group: LineGroup) {
    longPressed = false;
    if (event.button !== 0) return;
    start = { x: event.clientX, y: event.clientY };
    timer = setTimeout(() => {
      longPressed = true;
      onvariants(group);
    }, 500);
  }
  const release = () => clearTimeout(timer);
  function move(event: PointerEvent) {
    if (Math.hypot(event.clientX - start.x, event.clientY - start.y) > 10) release();
  }
  $effect(() => release);
</script>

<BottomSheet label="Linee" resizable {onclose}>
  {#snippet header()}
    <div class="sheet-head">
      <h2>Linee</h2>
      <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
    </div>
    <div class="actions">
      <button type="button" class="icon-button filters" class:dot={filtersChanged} onclick={onfilters} title="Filtri" aria-label="Filtri">
        <Icon name="tune" />
      </button>
      <button
        type="button"
        class="icon-button"
        class:on={allSelected}
        onclick={() => onset(allKeys, true)}
        title="Seleziona tutte le linee mostrate"
        aria-label="Seleziona tutte le linee mostrate"
      >
        <Icon name="selectAll" />
      </button>
      <button
        type="button"
        class="icon-button"
        class:on={selected.size > 0}
        onclick={onclear}
        title="Deseleziona tutte"
        aria-label="Deseleziona tutte"
      >
        <Icon name="deselectAll" />
      </button>
      {#if !searching}
        <button type="button" class="icon-button" onclick={() => (searching = true)} title="Cerca linea" aria-label="Cerca linea">
          <Icon name="search" />
        </button>
      {/if}
    </div>
    {#if searching}
      <div class="search">
        <Icon name="search" />
        <!-- svelte-ignore a11y_autofocus -->
        <input type="text" placeholder="Cerca linea" aria-label="Cerca linea" bind:value={query} autofocus />
        <button
          type="button"
          class="icon-button"
          aria-label="Chiudi ricerca"
          onclick={() => {
            searching = false;
            query = '';
          }}
        >
          <Icon name="close" />
        </button>
      </div>
    {/if}
    {#if chips.length > 0}
      <div class="chips">
        {#each chips as line (line.group.shortName)}
          <button
            type="button"
            class="chip"
            title={`Deseleziona linea ${line.group.shortName}`}
            aria-label={`Deseleziona linea ${line.group.shortName}`}
            onclick={() => onset(line.variants.map((v) => v.key), false)}
          >
            <LineBadge route={line.route} label={line.group.shortName} />
          </button>
        {/each}
      </div>
    {/if}
  {/snippet}

  <div class="grid">
    {#each visible as line (line.group.shortName)}
      {@const keys = line.variants.map((v) => v.key)}
      {@const state = selectionState(keys, selected)}
      {@const colors = badgeColors(line.route)}
      <button
        type="button"
        class="line"
        aria-label={`Linea ${line.group.shortName}`}
        aria-pressed={state === 'all' ? 'true' : state === 'some' ? 'mixed' : 'false'}
        onpointerdown={(e) => press(e, line.group)}
        onpointermove={move}
        onpointerup={release}
        onpointerleave={release}
        onpointercancel={release}
        oncontextmenu={(e) => {
          e.preventDefault();
          release();
          onvariants(line.group);
        }}
        onclick={() => {
          if (!longPressed) onset(keys, state !== 'all');
          longPressed = false;
        }}
      >
        <span class="circle" style:background={colors.fill} style:border-color={colors.border ?? 'transparent'}>
          {line.group.shortName}
        </span>
        <span class="state {state}">
          {#if state === 'all'}
            <Icon name="checkCircle" size={14} />
          {:else if state === 'some'}
            <Icon name="removeCircle" size={14} />
          {/if}
        </span>
      </button>
    {/each}
  </div>
</BottomSheet>

<style>
  .actions {
    display: flex;
    gap: 8px;
  }
  .on {
    color: var(--primary);
  }
  .filters {
    position: relative;
  }
  .filters.dot::after {
    content: '';
    position: absolute;
    top: 8px;
    right: 8px;
    width: 8px;
    height: 8px;
    border-radius: 50%;
    background: #ba1a1a;
  }
  .search {
    display: flex;
    align-items: center;
    gap: 8px;
    margin-top: 8px;
    padding-left: 12px;
    border: 1px solid var(--outline);
    border-radius: 4px;
  }
  .search input {
    flex: 1;
    min-width: 0;
    border: none;
    outline: none;
    background: none;
    font-size: 1rem;
  }
  .chips {
    display: flex;
    gap: 8px;
    margin-top: 8px;
    padding-bottom: 4px;
    overflow-x: auto;
  }
  .chip {
    flex-shrink: 0;
    padding: 0;
    border: none;
    background: none;
    cursor: pointer;
  }
  .chip :global(.badge) {
    min-width: 40px;
    height: 40px;
    border-radius: 20px;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(64px, 1fr));
    gap: 12px;
    padding-top: 12px;
    border-top: 1px solid var(--surface-highest);
  }
  .line {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 2px;
    padding: 0;
    border: none;
    background: none;
    cursor: pointer;
    user-select: none;
    -webkit-user-select: none;
    -webkit-touch-callout: none;
  }
  .circle {
    display: flex;
    align-items: center;
    justify-content: center;
    width: 56px;
    height: 56px;
    box-sizing: border-box;
    overflow: hidden;
    border: 3px solid;
    border-radius: 50%;
    color: #fff;
    font-weight: 700;
    font-size: 13px;
    white-space: nowrap;
  }
  .state {
    height: 14px;
    line-height: 0;
  }
  .state.all {
    color: #388e3c;
  }
  .state.some {
    color: #f57c00;
  }
</style>
