// Copia l'output della pipeline in public/data, così Vite lo serve in locale.
// Anche in CI: il workflow genera pipeline/out prima della build.
import { cp, rm, stat } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

const source = fileURLToPath(new URL('../../pipeline/out', import.meta.url));
const target = fileURLToPath(new URL('../public/data', import.meta.url));

try {
  await stat(`${source}/manifest.json`);
} catch {
  console.error(`Dati non trovati in ${source}. Eseguire: python pipeline/build_data.py --input-dir gtt_gtfs`);
  process.exit(1);
}

await rm(target, { recursive: true, force: true });
await cp(source, target, { recursive: true });
console.log(`Dati copiati in ${target}`);
