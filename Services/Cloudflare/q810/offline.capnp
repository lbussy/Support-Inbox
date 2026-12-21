using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="test",worker=(compatibilityDate="2026-11-01",globalOutbound="mock",
 modules=[(name="test.mjs",esModule=embed "test.mjs"),(name="plan.mjs",esModule=embed "plan.mjs"),
 (name="candidate.mjs",esModule=embed "candidate.mjs"),(name="driver.mjs",esModule=embed "driver.mjs")],
 durableObjectNamespaces=[(className="Test",uniqueKey="offline-only",enableSql=true)],
 durableObjectStorage=(localDisk="files"),bindings=[(name="TEST",durableObjectNamespace="Test")])),
(name="files",disk=(path="sqlite",writable=true)),
(name="mock",worker=(compatibilityDate="2026-11-01",modules=[(name="mock.mjs",esModule=embed "mock.mjs")]))
]);
