<script lang="ts">
  import Icon, { type IconName } from './Icon.svelte';

  // Pulsanti sempre visibili; il menu espanso aggiunge le etichette e le impostazioni.
  let {
    expanded,
    showStops,
    showZoomButtons,
    dataDate,
    onlines,
    onfavorites,
    ontogglestops,
    onnearby,
    ontogglezoom,
  }: {
    expanded: boolean;
    showStops: boolean;
    showZoomButtons: boolean;
    dataDate: string | null; // data degli orari pubblicati da GTT
    onlines: () => void;
    onfavorites: () => void;
    ontogglestops: () => void;
    onnearby: () => void;
    ontogglezoom: () => void;
  } = $props();
</script>

{#snippet button(icon: IconName, label: string, onclick: () => void, active: boolean | undefined)}
  <button
    type="button"
    class="fab"
    class:extended={expanded}
    class:active
    aria-pressed={active}
    aria-label={label}
    title={expanded ? undefined : label}
    {onclick}
  >
    <Icon name={icon} />
    {#if expanded}<span>{label}</span>{/if}
  </button>
{/snippet}

<nav>
  {@render button('bus', 'Linee', onlines, undefined)}
  {@render button('place', 'Fermate in vista', ontogglestops, showStops)}
  {@render button('nearMe', 'Linee vicino a te', onnearby, undefined)}
  {@render button('star', 'Preferiti', onfavorites, undefined)}
  {#if expanded}
    <p>Impostazioni</p>
    {@render button('zoomIn', 'Pulsanti zoom', ontogglezoom, showZoomButtons)}
    {#if dataDate}
      <p class="date">Orari GTT del {dataDate}</p>
    {/if}
  {/if}
</nav>

<style>
  nav {
    position: absolute;
    top: 12px;
    left: 12px;
    z-index: 3;
    display: flex;
    flex-direction: column;
    align-items: flex-start;
    gap: 8px;
  }
  p {
    margin: 8px 0 0 4px;
    font-size: 0.7rem;
    font-weight: 700;
    color: var(--on-surface-variant);
  }
  .date {
    padding: 4px 8px;
    border-radius: 8px;
    background: var(--surface);
    font-weight: 500;
  }
</style>
