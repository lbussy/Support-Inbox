import { MiB, requireThat, sha } from './contract.mjs';

// Reviewed offline schedule. Both deployments compile the same table, but
// only serve their own row. Account headroom never relies on remote polling.
const schedule = new Map([
  ['wsprrypi', { base: 200, pilot: 28, extended: 80, pilotCount: 2, requests: 180, provider: 250 }],
  ['qrssmac', { base: 250, pilot: 52, extended: 128, pilotCount: 1, requests: 320, provider: 450 }],
]);

export const pool = 450 * MiB;
export const floor = 1024 * MiB;

export function partition(project, stage) {
  const row = schedule.get(project);
  requireThat(row && ['intake', 'pilot', 'extended', 'controls'].includes(stage), 'partition');
  const environment = stage === 'intake' ? 'intake' : 'qualification';
  const full = environment === 'intake';
  const pilot = stage === 'pilot';
  const root = full ? '/Incoming/' : '/_Qualification/Incoming/';
  // Synthetic reference to one immutable account, registration and App Folder per project.
  const namespace = sha(['app-folder-v2', project, environment, 'sample-' + project,
    'offline', 'sample-folder-' + project].join('\0'));
  return Object.freeze({ project, environment, namespace, root, daily: 4, concurrent: 1,
    initial: row.base * MiB, stage,
    campaign: (full ? 450 : stage === 'extended' ? row.extended : row.pilot) * MiB,
    reservations: pilot ? row.pilotCount : stage === 'extended' ? 60 : 4096,
    requests: pilot ? row.requests : 2000, provider: pilot ? row.provider : 3000,
    transferBytes: (pilot ? row.pilot : row.extended - row.pilot) * MiB });
}
