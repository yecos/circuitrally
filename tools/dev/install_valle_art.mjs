import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const target = path.join(root, 'assets', 'rally', 'valle_andino');
function valid(dir) {
  try {
    let count = 0;
    for (const family of ['architecture','vegetation','natural','infrastructure']) {
      const catalog = JSON.parse(fs.readFileSync(path.join(dir, family, 'catalog.json'), 'utf8'));
      for (const asset of catalog.assets) {
        for (const lod of asset.lods) {
          const rel = lod.file.replace('res://assets/rally/valle_andino/', '');
          if (!fs.existsSync(path.join(dir, rel))) return false;
        }
        count++;
      }
    }
    return count === 24;
  } catch { return false; }
}
if (fs.existsSync(target)) {
  if (valid(target)) { console.log('VALLE_ART_INSTALLED: 24 modelos existentes'); process.exit(0); }
  console.error('El paquete local está incompleto. Renómbralo para conservar tus cambios antes de volver a instalar.');
  process.exit(1);
}
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'circuitrally-art-'));
try {
  const clone = path.join(tmp, 'repo');
  const result = spawnSync('gh', ['repo','clone','yecos/circuitrally-playtest-assets',clone,'--','--depth','1'], {stdio:'inherit'});
  if (result.status !== 0) throw new Error('Acepta la invitación privada de GitHub y comprueba gh auth status.');
  const src = path.join(clone,'assets','rally','valle_andino');
  if (!valid(src)) throw new Error('Paquete privado incompleto');
  fs.mkdirSync(path.dirname(target), {recursive:true});
  fs.cpSync(src,target,{recursive:true,errorOnExist:true,force:false});
  console.log('VALLE_ART_INSTALLED: 24 modelos. Importa el proyecto en Godot y abre Valle Andino Playtest.');
} catch (err) { console.error(err.message); process.exitCode = 1; }
finally { fs.rmSync(tmp,{recursive:true,force:true}); }
