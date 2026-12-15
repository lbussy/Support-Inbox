import { requireThat } from './contract.mjs';

// Private binding only. The binding owns transport credentials. Never follow
// redirects or forward reporter headers. No global fetch fallback.
export class Provider {
  constructor(binding, writer, namespace) {
    this.binding = binding;
    this.writer = writer;
    this.namespace = namespace;
  }

  async #call(route, args, body, signal) {
    const timeout = AbortSignal.timeout(5000);
    const response = await this.binding.fetch('https://store.invalid/' + route, {
      method: 'POST', redirect: 'manual', body,
      headers: { 'x-writer': this.writer, 'x-namespace': this.namespace, 'Dropbox-API-Arg': JSON.stringify(args) },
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
    return JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(buffer.subarray(0, size)));
  }

  async write(op, data, signal) {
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

  metadata(path) { return this.#call('metadata', { path }); }

  // No trusted per-operation journal on this binding. Never invent proof.
  audit() { return null; }
}
