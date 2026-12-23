<script lang="ts">
  import Icon from './Icon.svelte';

  let { active, ontoggle }: { active: boolean; ontoggle: () => void } = $props();
  const label = $derived(active ? 'Togli dai preferiti' : 'Aggiungi ai preferiti');
</script>

<button type="button" class="icon-button" class:active aria-pressed={active} aria-label={label} title={label} onclick={ontoggle}>
  <Icon name={active ? 'star' : 'starOutline'} />
</button>

<style>
  .active {
    color: var(--primary);
  }
</style>
