import { partition } from './partition.mjs';
import { requireThat, digest, profiles } from './contract.mjs';

// Normalize just the fields used by the signed record. Never accept a
// case-folded match alone or a deleted entry with stale file fields.
export function fileMetadata(meta, path) {
  requireThat(meta && (!Object.hasOwn(meta, '.tag') || meta['.tag'] === 'file') &&
    meta.path_display === path && meta.path_lower === path.toLowerCase() &&
    digest(meta.content_hash) && Number.isSafeInteger(meta.size) && meta.size > 0 &&
    typeof meta.id === 'string' && /^id:[!-~]{1,128}$/.test(meta.id) &&
    typeof meta.rev === 'string' && /^[a-z0-9]{1,128}$/.test(meta.rev));
  return { path, hash: meta.content_hash, id: meta.id, rev: meta.rev, size: meta.size };
}

// Private binding only. The binding owns transport credentials. Never follow
// redirects or forward reporter headers. No global fetch fallback.
export class Provider {
  constructor(binding, writer, namespace, project, beforeWrite, destinationNamespace, stage = 'pilot') {
    requireThat(digest(writer) && digest(namespace) && typeof binding?.fetch === 'function');
    requireThat(['wsprrypi', 'qrssmac'].includes(project) && typeof beforeWrite === 'function');
    requireThat(destinationNamespace === undefined ? namespace === partition(project, "pilot").namespace :
      project === "wsprrypi" && namespace === destinationNamespace);
    requireThat(stage === 'pilot' || (stage === 'intake' && destinationNamespace && project === 'wsprrypi'));
    this.root = partition(project, stage).root;
    this.project = project;
    this.beforeWrite = beforeWrite;
    this.binding = binding;
    this.writer = writer;
    this.namespace = namespace;
  }

  async #call(route, args, body, signal) {
    const timeout = AbortSignal.timeout(5000);
    const rpc = route === 'get_metadata';
    const endpoint = rpc ? 'https://api.invalid/2/files/' : 'https://content.invalid/2/files/';
    const headers = { 'x-writer': this.writer, 'x-namespace': this.namespace,
      'content-type': rpc ? 'application/json' : 'application/octet-stream' };
    if (!rpc) headers['Dropbox-API-Arg'] = JSON.stringify(args);
    const response = await this.binding.fetch(endpoint + route, {
      method: 'POST', redirect: 'manual', headers, body: rpc ? JSON.stringify(args) : body,
      signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
    });
    requireThat(response.status === 200, 'provider');
    const buffer = Buffer.alloc(16384);
    let size = 0, reads = 0;
    for await (const part of response.body) {
      requireThat(part.length && ++reads <= 256 && part.length <= buffer.length - size);
      buffer.set(part, size);
      size += part.length;
    }
    const result = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(buffer.subarray(0, size)));
    if (rpc) requireThat(result?.['.tag'] === 'file');
    const path = args.commit?.path ?? args.path;
    return path ? fileMetadata(result, path) : result;
  }

  #destination(path) {
    requireThat(typeof path === 'string' && path.length <= 512);
    requireThat(path.startsWith(this.root));
    const match = /^([a-f0-9]{32})\/(wsprrypi|qrssmac)-support-[0-9A-HJKMNP-TV-Z]{4}(?:-[0-9A-HJKMNP-TV-Z]{4}){2}-[a-f0-9]{32}\.(tar\.gz|zip)\.age(\.receipt\.json)?$/.exec(path.slice(this.root.length));
    requireThat(match && match[2] === this.project && match[3] === (this.project === 'wsprrypi' ? 'tar.gz' : 'zip'));
    return { id: match[1], receipt: Boolean(match[4]) };
  }

  async write(op, data, signal) {
    const target = this.#destination(op.path);
    requireThat(target.id === op.id && target.receipt === (op.kind === 'receipt'));
    requireThat(data.length === op.length && digest(op.hash) && Number.isSafeInteger(op.offset) && op.offset >= 0);
    const cap = profiles.get(this.project).cap;
    if (op.kind === 'unit' || op.kind === 'finish') {
      requireThat(op.offset + data.length <= cap);
      if (op.offset > 0) requireThat(typeof op.session === 'string' && /^[!-~]{1,256}$/.test(op.session));
      else requireThat(op.session == null);
      if (op.kind === 'unit') requireThat(data.length > 0 && data.length <= 262144);
      else requireThat(op.offset > 0 && data.length === 0);
    } else requireThat(op.kind === 'receipt' && data.length > 0 && data.length <= 16384);
    signal?.throwIfAborted();
    this.beforeWrite();
    const cursor = { session_id: op.session, offset: op.offset };
    const commit = { path: op.path, mode: 'add', autorename: false, strict_conflict: true };
    const hash = { content_hash: op.hash };
    if (op.kind === 'unit') {
      if (!op.session) return this.#call('upload_session/start', { ...hash, close: false }, data, signal);
      const result = await this.#call('upload_session/append_v2', { cursor, ...hash, close: false }, data, signal);
      requireThat(result === null);
      return;
    }
    if (op.kind === 'finish')
      return this.#call('upload_session/finish', { cursor, commit, ...hash }, data, signal);
    requireThat(op.kind === 'receipt');
    return this.#call('upload', { ...commit, ...hash }, data, signal);
  }

  metadata(path) {
    this.#destination(path);
    return this.#call('get_metadata', { path });
  }

  // No trusted per-operation journal on this binding. Never invent proof.
  audit() { return null; }
}
