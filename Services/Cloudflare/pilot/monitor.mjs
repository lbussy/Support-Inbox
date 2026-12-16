// Live supervision only. Never retain request bodies, URLs, or credentials.
// Reserve a driver request before dispatch so delayed traces cannot free capacity.
export class Monitor {
  #expected = new Map();
  #failure;
  #denied = 0;
  #objects = 0;
  #cpu = 0;

  #check(condition, reason) {
    if (!condition) this.#failure ??= reason;
    if (this.#failure) throw new Error(this.#failure);
  }

  reserve(marker, route, status = 200) {
    this.#check(!this.#expected.has(marker) && /^[a-f0-9]{32}$/.test(marker) &&
      ['ready','admit','unit','complete','record','stop'].includes(route) &&
      (status === 200 || (status === 403 && route === 'ready')), 'invalid reservation');
    this.#check(this.total < (route === 'stop' ? 180 : 179), 'request ceiling');
    this.#expected.set(marker, { route, status, edge:false, object:false });
  }

  observe({ marker, route, status, object, cpu, wall, ok }) {
    this.#check(ok === true && typeof object === 'boolean' && Number.isFinite(cpu) &&
      cpu >= 0 && cpu < 10 && Number.isFinite(wall) && wall >= 0, 'invalid telemetry or CPU breach');
    this.#cpu = Math.max(this.#cpu, cpu);
    const op = this.#expected.get(marker);
    if (!op && !object && status === 403) {
      this.#denied++;
      this.#check(this.total <= 180, 'request ceiling');
      return;
    }
    this.#check(op && op.route === route && op.status === status, 'unexpected operation');
    const key = object ? 'object' : 'edge';
    this.#check(!op[key] && (!object || (status === 200 && ++this.#objects <= 720)), 'unexpected dispatch');
    op[key] = true;
  }

  get total() { return this.#expected.size + this.#denied; }
  snapshot() {
    this.#check(true);
    const missing = [...this.#expected.values()].filter(op => !op.edge).length;
    return { total:this.total, backgroundDenied:this.#denied, objects:this.#objects, maxCPU:this.#cpu, missing };
  }
}

// Connect the driver and a live trace stream without logging raw request data.
// Each marked request is counted once even when object and edge traces arrive out of order.
export function supervise(endpoint, send, markerForRequest) {
  const monitor = new Monitor();
  let failure, readyProbeSent = false;
  const snapshot = () => {
    if (failure) throw failure;
    return monitor.snapshot();
  };
  return {
    snapshot,
    reserveDenial(marker) { monitor.reserve(marker,'ready',403); },
    trace(event) {
      try {
        const request = event.event.request;
        const marker = new Headers(request.headers).get('x-inbox-trial');
        const object = !!event.durableObjectId || /durable/i.test(event.executionModel);
        monitor.observe({
          marker, object, route: new URL(request.url).pathname.slice(1),
          status: event.event.response?.status, cpu: event.cpuTime, wall: event.wallTime,
          ok: !event.truncated && event.outcome === 'ok',
        });
      } catch {
        failure = new Error('Trace mismatch or resource limit');
        throw failure;
      }
    },
    async send(url, init) {
      const target = new URL(url);
      const route = target.pathname.slice(1);
      const local = target.origin === endpoint;
      const stop = local && route === 'stop';
      if (!stop) snapshot();
      if (!local) return send(url,init);
      const marker = markerForRequest();
      const expected = route === 'ready' && !readyProbeSent ? 403 : 200;
      if (route === 'ready') readyProbeSent = true;
      if (!failure) monitor.reserve(marker,route,expected);
      const response = await send(url,{...init,headers:{...init.headers,'x-inbox-trial':marker}});
      if (response.status !== expected) {
        failure = new Error(route + ' returned HTTP ' + response.status);
        throw failure;
      }
      return response;
    },
  };
}
