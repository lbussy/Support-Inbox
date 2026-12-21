using Workerd = import "/workerd/workerd.capnp";
const config :Workerd.Config = (services=[
(name="test",worker=(compatibilityDate="2026-11-01",globalOutbound="mock",
 modules=[(name="test.mjs",esModule=embed "test.mjs"),(name="plan.mjs",esModule=embed "plan.mjs"),
 (name="front.mjs",esModule=embed "front.mjs"),(name="candidate.mjs",esModule=embed "candidate.mjs"),(name="driver.mjs",esModule=embed "driver.mjs")],
 durableObjectNamespaces=[(className="Test",uniqueKey="offline-only",enableSql=true)],
 durableObjectStorage=(localDisk="files"),bindings=[(name="FRONT",service="front"),(name="TEST",durableObjectNamespace="Test")])),
(name="front",worker=(compatibilityDate="2026-11-01",globalOutbound="mock",
 modules=[(name="front.mjs",esModule=embed "front.mjs")],
 bindings=[(name="PHASE",text="E"),(name="START",text="MOCK_TIME"),(name="HOST",text="si-q810-r2.offline.workers.dev"),(name="DRIVER",text="1111111111111111111111111111111111111111111111111111111111111111"),(name="STOP",text="2222222222222222222222222222222222222222222222222222222222222222"),(name="CORE",service="core")])),
(name="core",worker=(compatibilityDate="2026-11-01",globalOutbound="mock",
 modules=[(name="candidate.mjs",esModule=embed "candidate.mjs")],durableObjectNamespaces=[(className="Screen",uniqueKey="local-screen",enableSql=true)],durableObjectStorage=(localDisk="files"),
 bindings=[(name="PHASE",text="E"),(name="START",text="MOCK_TIME"),(name="OPEN",text="101"),(name="CLOSED",text="102"),(name="PR",text="103"),(name="ADMIN",text="3333333333333333333333333333333333333333333333333333333333333333"),(name="KEY",text="4444444444444444444444444444444444444444444444444444444444444444"),(name="READER",text="5555555555555555555555555555555555555555555555555555555555555555"),(name="SEAL",text="7777777777777777777777777777777777777777777777777777777777777777"),(name="SCREEN",durableObjectNamespace="Screen")])),
(name="files",disk=(path="sqlite",writable=true)),
(name="mock",worker=(compatibilityDate="2026-11-01",modules=[(name="mock.mjs",esModule=embed "mock.mjs")]))
]);
