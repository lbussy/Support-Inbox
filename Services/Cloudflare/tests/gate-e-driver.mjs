export default {
  async test(ctrl, env) {
    async function check(path, key, status, state) {
      const response = await env.TARGET.fetch('https://wsprrypi.invalid/' + path,
        { method: 'POST', headers: { 'x-control': key } });
      if (response.status !== status || await response.text() !== (state ? JSON.stringify({ state }) : ''))
        throw Error('Unexpected control response');
    }
    await check('probe', env.STOP_KEY, 403);
    await check('admit', env.PROBE_KEY, 403);
    await check('probe', env.PROBE_KEY, 200, 'control-only');
    if (env.SCENARIO === 'shutdown') {
      await check('stop', env.PROBE_KEY, 403);
      await check('stop', env.STOP_KEY, 200, 'stopped');
      await check('probe', env.PROBE_KEY, 403);
      return;
    }
    if (env.SCENARIO !== 'quota') throw Error('Unknown control scenario');
    const probes = await Promise.all(Array.from({ length: 4 }, () =>
      env.TARGET.fetch('https://wsprrypi.invalid/probe', { method: 'POST', headers: { 'x-control': env.PROBE_KEY } })));
    if (probes.map(r => r.status).sort().join() !== '200,200,403,403') throw Error('Probe cap');
    await Promise.all(probes.map(r => r.text()));
    await check('stop', env.PROBE_KEY, 403);
    await check('stop', env.STOP_KEY, 200, 'stopped');
    await check('probe', env.PROBE_KEY, 403);
    await check('stop', env.STOP_KEY, 200, 'stopped');
  },
};
