# 还款宝（repaymentPlan）

个人信用卡 / 借贷还款管理 HarmonyOS 应用。按账单月管理各借贷平台的欠款与还款记录，跟踪还款进度与利息支出。

- **包名**：`com.dw.repaymentplan`
- **版本**：1.0.0（versionCode 1000000）
- **兼容 SDK**：HarmonyOS 6.1.1(24)，targetSdkVersion 26.0.0
- **设备**：phone

## 功能特性

### 首页（Index）
- 按月份展示负债总览：总欠款、已还、剩余汇总卡片
- 月份切换；左滑月份卡片可删除整月负债与还款记录（二次确认）
- 记录负债弹窗：选择平台、欠款金额、备注；支持**从历史月份复制负债**（可选）
- 目标月已有负债记录时弹窗内橙色提示（不阻止重复记录）

### 月详情（DebtDetailPage）
- 平台卡手风琴布局：平铺显示各平台欠款卡（剩余、进度条、欠款/已还），**点击展开**该平台的还款记录与操作按钮，再次点击收起
- 展开态支持：记一笔还款（正常还款 / POS 机刷卡含手续费与利息支出）、修改欠款
- 长按平台卡删除该平台负债（级联删除还款记录）
- 添加负债必须先选择借贷平台，无平台时自动引导跳转平台管理
- 空月支持引导添加或一键复制历史月份

### 借贷平台管理（CreditCardPage）
- 维护借贷平台（信用卡等）：名称、额度、还款日
- 支持编辑、删除；删除前校验关联负债

### 趋势（TrendPage）
- 按月统计欠款 / 已还趋势图表

## 技术栈

- **语言**：ArkTS（严格模式），ArkUI 声明式 UI，V1 状态管理（`@Component` / `@State`）
- **数据**：RDB 关系型数据库（`@ohos.data.relationalStore`），无网络依赖、无第三方依赖
- **导航**：Navigation + 系统路由表（`router_map.json`）
- **UI**：全 App 写死浅色主题，颜色常量统一在 `entry/src/main/ets/common/Colors.ets`

## 项目结构

```
AppScope/
entry/src/main/
  ets/
    pages/          # 页面：Index / DebtDetailPage / CreditCardPage / TrendPage
    database/       # DebtDb.ets：RDB 封装（credit_card / debt / repayment 三表）
    common/         # Colors.ets 颜色常量
    entryability/   # EntryAbility
  resources/        # 资源（含 profile/router_map.json 路由表）
dist/               # 发布产物（release 签名 .app / .hap）
```

### 数据表

| 表 | 说明 |
|---|---|
| `credit_card` | 借贷平台：名称、额度、还款日 |
| `debt` | 负债：绑定平台、欠款总额、已还、账单月、备注 |
| `repayment` | 还款记录：金额、渠道（正常/POS 机）、手续费、日期、备注 |

数据库路径：`/data/app/el2/100/database/com.dw.repaymentplan/entry/rdb/repayment_plan.db`

## 构建与运行

### 前置
- DevEco Studio（含 HarmonyOS SDK）
- 已配置签名（见 `build-profile.json5` 的 `signingConfigs`）

### 命令行（devecocli）

```powershell
# 静态检查（改完代码先跑）
# debug 构建并安装到真机
devecocli build --build-mode debug --signing-config default --assemble-type assembleHap
devecocli run --skip-build --device "HUAWEI Mate 80 Pro"

# release 构建（发布产物）
devecocli build --build-mode release --signing-config default_release --assemble-type assembleApp
```

release 构建完成后将产物同步至 `dist/`：
- `build/outputs/default/repaymentPlan-default-signed.app` → `dist/还款宝-v1.0.0-release-signed.app`
- `entry/build/default/outputs/default/entry-default-signed.hap` → `dist/还款宝-v1.0.0-release-signed.hap`

### DevEco Studio

直接打开项目根目录，选择设备后 Run。

## 签名说明

| 配置 | 用途 |
|---|---|
| `default` | debug 调试签名（本地调试、真机覆盖安装） |
| `default_release` | AGC 发布签名（上架 / 发布产物） |

两者 appId 不同，release 包无法覆盖安装 debug 版（错误码 9568322），需先卸载。

## 开发约定

- 页面均为 V1 状态管理；`@Component` 内不使用 getter（ArkTS transform 会丢弃）
- 失败场景返回 `boolean` / 哨兵值，不 throw（ArkTS 对 throw 类型有限制）
- 输入框统一 `.placeholderColor(AppColors.PLACEHOLDER)`（#999999），保证深色模式下可见
- 路由：`debtDetail`（param string=按月 / number=按负债 id）、`creditCard`、`trend`

## 隐私

应用无网络权限、不采集任何个人数据，所有数据仅存储在本机数据库。详见 `dist/还款宝-隐私政策.md`。
