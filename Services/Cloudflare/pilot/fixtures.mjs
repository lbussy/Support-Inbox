import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { random, sha, requireThat } from '../src/contract.mjs';
import { issue, project, sizes } from './shared.mjs';

function tool(program, args, input) {
  const result = spawnSync(program, args, { input, maxBuffer: 32 * 1048576, stdio: ['pipe','pipe','pipe'] });
  requireThat(result.status === 0, 'synthetic fixture tool failed');
  return result.stdout;
}

// Build a one-member synthetic tar stream in memory. gzip permits trailing zero padding.
function archive(size) {
  const payload = randomBytes(size - 32768);
  const header = Buffer.alloc(512);
  header.write('synthetic.bin');
  const octal = (offset, width, n) => header.write(n.toString(8).padStart(width - 1, '0'), offset);
  octal(100, 8, 384);
  octal(108, 8, 0);
  octal(116, 8, 0);
  octal(124, 12, payload.length);
  octal(136, 12, 0);
  header.fill(32, 148, 156);
  header.write('0', 156);
  header.write('ustar', 257);
  header.write('00', 263);
  const checksum = header.reduce((sum, n) => sum + n, 0);
  header[154] = 0;
  octal(148, 7, checksum);
  return gzipSync(Buffer.concat([header, payload, Buffer.alloc(1024)]));
}

export function generate() {
  const identity = tool('age-keygen', []);
  const recipient = tool('age-keygen', ['-y'], identity).toString().trim();
  const encrypt = input => tool('age', ['-r', recipient], input);
  const overhead = encrypt(Buffer.alloc(1)).length - 1;
  return sizes.map(size => {
    let n = size - overhead;
    for (let i = 0; i < 4; i++) n = size - overhead - 16 * (Math.ceil(n / 65536) - 1);
    const compressed = archive(size);
    requireThat(compressed.length <= n);
    const plain = Buffer.alloc(n);
    compressed.copy(plain);
    const data = encrypt(plain);
    requireThat(data.length === size);
    const id = random(16);
    const receipt = Buffer.from(JSON.stringify({
      schema_version:1, project_id:project, case_id:'ABCD-EFGH-JKMN', artifact_id:id,
      created_at_utc:new Date().toISOString().slice(0,19) + 'Z', bundle_encryption_key_id:'wsprrypi-bundle-2026-01',
      encrypted_filename:'wsprrypi-support-ABCD-EFGH-JKMN-' + id + '.tar.gz.age',
      encrypted_size:size, encrypted_sha256:sha(data), archive_filename:'synthetic.tar.gz',
      archive_size:n, archive_sha256:sha(plain), upload_state:'encrypted_artifact_downloaded', issue_url:issue,
    }));
    return { data, receipt };
  });
}
