<script lang="ts">
  import type { Snippet } from 'svelte';
  import Icon from './Icon.svelte';

  // Foglio dal basso come showModalBottomSheet; con `resizable` si trascina la maniglia (35–85%).
  let {
    label,
    onclose,
    resizable = false,
    title,
    actions,
    header,
    children,
  }: {
    label: string;
    onclose: () => void;
    resizable?: boolean;
    title?: Snippet; // al posto di `label` nell'intestazione
    actions?: Snippet; // pulsanti accanto a quello di chiusura
    header?: Snippet; // contenuto fisso sotto il titolo
    children: Snippet;
  } = $props();

  let height = $state(60);
  let dragging = false;
  let dialog: HTMLElement;

  function drag(event: PointerEvent) {
    if (!dragging) return;
    const percent = ((window.innerHeight - event.clientY) / window.innerHeight) * 100;
    height = Math.min(85, Math.max(35, percent));
  }

  $effect(() => {
    const previous = document.activeElement as HTMLElement | null;
    if (!dialog.contains(document.activeElement)) dialog.focus();
    return () => previous?.focus();
  });

  function onkeydown(event: KeyboardEvent) {
    if (event.key === 'Escape') onclose();
  }
</script>

<div class="backdrop" role="presentation" onclick={onclose}></div>
<div
  class="sheet"
  role="dialog"
  aria-label={label}
  tabindex="-1"
  bind:this={dialog}
  style:height={resizable ? `${height}dvh` : null}
  {onkeydown}
>
  {#if resizable}
    <div
      class="handle"
      role="presentation"
      onpointerdown={(e) => {
        dragging = true;
        e.currentTarget.setPointerCapture(e.pointerId);
      }}
      onpointermove={drag}
      onpointerup={() => (dragging = false)}
      onpointercancel={() => (dragging = false)}
    ></div>
  {/if}
  <div class="top">
    <div class="sheet-head">
      <h2>
        {#if title}{@render title()}{:else}{label}{/if}
      </h2>
      <span class="head-actions">
        {@render actions?.()}
        <button type="button" class="icon-button" onclick={onclose} aria-label="Chiudi"><Icon name="close" /></button>
      </span>
    </div>
    {@render header?.()}
  </div>
  <div class="body">{@render children()}</div>
</div>

<style>
  .backdrop {
    position: fixed;
    inset: 0;
    z-index: 10;
    background: rgba(0, 0, 0, 0.4);
  }
  .sheet {
    position: fixed;
    bottom: 0;
    left: 50%;
    transform: translateX(-50%);
    z-index: 11;
    display: flex;
    flex-direction: column;
    width: min(100%, 640px);
    max-height: 85dvh;
    border-radius: 28px 28px 0 0;
    background: var(--surface-low);
    box-shadow: var(--shadow);
    outline: none;
  }
  .handle {
    flex-shrink: 0;
    height: 24px;
    cursor: ns-resize;
    touch-action: none;
  }
  .handle::after {
    content: '';
    display: block;
    width: 32px;
    height: 4px;
    margin: 10px auto;
    border-radius: 2px;
    background: var(--outline);
  }
  .top {
    flex-shrink: 0;
    padding: 8px 16px;
  }
  .handle + .top {
    padding-top: 0;
  }
  .head-actions {
    display: flex;
    flex-shrink: 0;
  }
  .body {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 0 16px calc(16px + env(safe-area-inset-bottom));
  }
</style>
