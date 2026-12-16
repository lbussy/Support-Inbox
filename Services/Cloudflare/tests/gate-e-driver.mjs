const base = 'https://wsprrypi-support-qualification.offline-test.workers.dev/';
export default {
  async test(ctrl, env) {
    async function check(path, key, status, state) {
      const response = await env.TARGET.fetch(base + path,
        { method: 'POST', headers: { authorization: 'Bearer ' + key } });
      if (response.status !== status || await response.text() !== (state ? JSON.stringify({ state }) : ''))
        throw Error('Unexpected control response');
    }
    await check('probe', env.STOP_KEY, 403);
    await check('admit', env.PROBE_KEY, 403);
    const payload = await env.TARGET.fetch(base + 'stop', {
      method: 'POST', headers: { authorization: 'Bearer ' + env.STOP_KEY }, body: 'x',
    });
    if (payload.status !== 403 || await payload.text() !== '') throw Error('Unexpected payload acceptance');
    const framed = await env.TARGET.fetch(base + 'probe', {
      method: 'POST', headers: { authorization: 'Bearer ' + env.PROBE_KEY, 'content-length': '0' },
    });
    if (framed.status !== 200 || await framed.text() !== '{"state":"control-only"}')
      throw Error('Framed probe status ' + framed.status);
    if (env.SCENARIO === 'shutdown') {
      await check('stop', env.PROBE_KEY, 403);
      await check('stop', env.STOP_KEY, 200, 'stopped');
      await check('probe', env.PROBE_KEY, 403);
      return;
    }
    if (env.SCENARIO !== 'quota') throw Error('Unknown control scenario');
    const probes = await Promise.all(Array.from({ length: 4 }, () =>
      env.TARGET.fetch(base + 'probe', { method: 'POST', headers: { authorization: 'Bearer ' + env.PROBE_KEY } })));
    if (probes.map(r => r.status).sort().join() !== '200,200,403,403') throw Error('Probe cap');
    await Promise.all(probes.map(r => r.text()));
    await check('stop', env.PROBE_KEY, 403);
    await check('stop', env.STOP_KEY, 200, 'stopped');
    await check('probe', env.PROBE_KEY, 403);
    await check('stop', env.STOP_KEY, 200, 'stopped');
  },
};
