<script lang="ts">
  import type { Route } from '../lib/gtfs';
  import { badgeColors } from '../lib/lines';

  let { route, label, small = false }: { route: Route | undefined; label: string; small?: boolean } = $props();
  const colors = $derived(badgeColors(route));
</script>

<span class="badge" class:small style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
  {label}
</span>
