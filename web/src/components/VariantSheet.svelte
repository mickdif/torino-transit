<script lang="ts">
  import { selectionState, type LineGroup, type VariantEntry } from '../lib/lines';
  import BottomSheet from './BottomSheet.svelte';
  import Icon from './Icon.svelte';

  let {
    group,
    entries,
    selected,
    onset,
    onclose,
  }: {
    group: LineGroup;
    entries: VariantEntry[];
    selected: ReadonlySet<string>;
    onset: (keys: string[], select: boolean) => void;
    onclose: () => void;
  } = $props();

  const title = $derived(group.longName ? `${group.shortName} - ${group.longName}` : group.shortName);
</script>

<BottomSheet label={title} {onclose}>
  {#snippet header()}
    <div class="sheet-head">
      <h2>{title}</h2>
      <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
    </div>
  {/snippet}

  {#each entries as entry (entry.id)}
    <label>
      <span class="text">
        {entry.label}
        {#if entry.landmark}<span class="mark"><Icon name="place" size={16} /></span>{/if}
      </span>
      <input
        type="checkbox"
        checked={selectionState(entry.keys, selected) !== 'none'}
        onchange={(e) => onset(entry.keys, e.currentTarget.checked)}
      />
    </label>
  {/each}
</BottomSheet>

<style>
  label {
    display: flex;
    align-items: center;
    gap: 16px;
    min-height: 56px;
    cursor: pointer;
  }
  .text {
    flex: 1;
  }
  .mark {
    color: var(--outline);
    vertical-align: middle;
  }
  input {
    width: 20px;
    height: 20px;
    accent-color: var(--primary);
  }
</style>
