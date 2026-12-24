# PT6 V6 architecture

```text
PToolsModelCore → PToolsModel → Demo / consumers
PToolsCore ─────┘

PToolsModelCore → PToolsNetworkModelCore → PooToolsNetwork
PToolsNetworkCore ───────────────────────┘
PTWebSecurityPolicy → PTWebBridge
```

ModelCore 和 NetworkModelCore 保持 Foundation-first；UIKit、Alamofire、HUD、Demo host 和真机能力不得反向进入纯数据核心。Network facade 只消费 typed response snapshot，不再通过 legacy adapter 跨越第三方 codec。
