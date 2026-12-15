# 世界经济（World Economy）

一个查看和分析全球宏观经济数据的 iOS app，SwiftUI + Swift Charts，iOS 17 起可用，在 iOS 26 上自动使用液态玻璃（Liquid Glass）效果。

## 功能

- **学堂**（有趣 + 科普）：17 个经济学派图鉴（古典、凯恩斯、奥地利、货币主义、新凯恩斯，到行为经济学、MMT、新制度经济学、新结构经济学、复杂经济学、甜甜圈经济学、气候经济学、新产业政策），每派都有通俗版和学术版；18 个概念的生活化词典，能直接跳到真实数据；思想时间线；用真实数据出题的每日猜题；“你来当央行行长”泰勒规则小游戏；每日经济冷知识。
- **学派会怎么说**：在通胀、失业、增长、政府债务、经常账户的指标页，按当前数据给出不同学派的解读。

- **总览**：世界 GDP、增速、通胀、失业；8 大经济体卡片；全球 GDP 构成环形图；增长、通胀、失业排行。
- **国家**：32 个经济体（含世界、欧盟），每个国家 13 项指标卡片、经济体检打分、痛苦指数。
- **指标详情**：可拖动查看任意年份的图表，10 年 / 20 年 / 全部范围，线性趋势线，趋势外推，均值、复合增速、波动率、R²、全球排名、历年数据表。
- **对比**：最多 8 个国家同图对比，任选指标，可指数化（起始年 = 100），附最新值排名和统计表。
- **分析**：增长–通胀象限图、菲利普斯曲线、任意两指标相关性、趋势外推、全球排名、痛苦指数排行、经济体检排行。
- **数据与设置**（首页右上角齿轮）：一键从世界银行刷新，本地缓存离线可用。

## 数据

世界银行开放数据 API（免费、无需密钥）。指标：GDP、实际增速、人均 GDP、CPI 通胀、失业率、贷款利率、实际利率、官方汇率、进出口占 GDP、经常账户、政府债务、人口。

安装包自带一份数据：GitHub Actions 构建时会运行 `scripts/fetch_seed.py` 下载最新快照；如果下载失败，就用仓库里的近似示例数据（`WorldEconomy/Resources/seed.json`）。App 打开后若数据超过 7 天会自动联网更新。

## 构建

推送到 `main` 或手动运行 **Actions → Build unsigned IPA**，会在 macOS runner 上：

1. 用 XcodeGen 根据 `project.yml` 生成工程；
2. `xcodebuild` 无签名编译 Release；
3. 打包 `Payload/WorldEconomy.app` 成 `WorldEconomy-unsigned.ipa`，上传为构建产物并发布到 Releases。

本地构建：`brew install xcodegen && xcodegen generate && open WorldEconomy.xcodeproj`。

未签名 IPA 需要用 AltStore、Sideloadly、TrollStore 等工具侧载。
