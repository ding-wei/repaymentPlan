import { DebtItem, MonthFee, formatAmount } from '../model/DebtModels';
import { DebtDb } from '../database/DebtDb';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppColors } from '../common/Colors';
import { ErrorHandler } from '../common/ErrorHandler';

const PAGE_BG: string = AppColors.PAGE_BG;
const CARD_BG: string = AppColors.CARD_BG;
const TEXT_MAIN: string = AppColors.TEXT_MAIN;
const TEXT_SUB: string = AppColors.TEXT_SUB;
const COLOR_DEBT: string = AppColors.COLOR_DEBT;
const COLOR_REMAIN: string = AppColors.COLOR_REMAIN;
const INPUT_BG: string = AppColors.INPUT_BG;

const CHART_HEIGHT: number = 150;
const BAR_WIDTH: number = 30;

/** 月度趋势项：该月负债总额 + 利息合计 */
class MonthTrend {
  month: string = '';
  debtTotal: number = 0;
  fee: number = 0;
}

@Builder
export function TrendBuilder() {
  TrendPage()
}

@Component
struct TrendPage {
  pathStack: NavPathStack = new NavPathStack();
  @State trends: MonthTrend[] = [];
  private db: DebtDb = DebtDb.getInstance();

  private loadTrends(): void {
    this.db.listDebts()
      .then((debts: DebtItem[]) => {
        const debtTotals = new Map<string, number>();
        for (const d of debts) {
          if (d.billingMonth === '') {
            continue;
          }
          const cur = debtTotals.get(d.billingMonth) ?? 0;
          debtTotals.set(d.billingMonth, cur + d.totalAmount);
        }
        return this.db.listMonthFees()
          .then((fees: MonthFee[]) => {
            const feeMap = new Map<string, number>();
            for (const f of fees) {
              feeMap.set(f.month, f.fee);
            }
            const months = new Set<string>();
            for (const m of debtTotals.keys()) {
              months.add(m);
            }
            for (const m of feeMap.keys()) {
              months.add(m);
            }
            const sorted = Array.from(months).sort();
            const list: MonthTrend[] = [];
            for (const m of sorted) {
              const t = new MonthTrend();
              t.month = m;
              t.debtTotal = Math.round((debtTotals.get(m) ?? 0) * 100) / 100;
              t.fee = feeMap.get(m) ?? 0;
              list.push(t);
            }
            this.trends = list;
          });
      })
      .catch((error: BusinessError) => {
        ErrorHandler.log(error, 'loadTrends');
      });
  }

  // ─── 统计 ───

  private maxDebtTotal(): number {
    let max = 0;
    for (const t of this.trends) {
      if (t.debtTotal > max) {
        max = t.debtTotal;
      }
    }
    return max;
  }

  private minDebtTotal(): number {
    let min = -1;
    for (const t of this.trends) {
      if (t.debtTotal > 0 && (min < 0 || t.debtTotal < min)) {
        min = t.debtTotal;
      }
    }
    return min < 0 ? 0 : min;
  }

  private avgDebtTotal(): number {
    if (this.trends.length === 0) {
      return 0;
    }
    let sum = 0;
    for (const t of this.trends) {
      sum += t.debtTotal;
    }
    return Math.round(sum / this.trends.length * 100) / 100;
  }

  private maxFee(): number {
    let max = 0;
    for (const t of this.trends) {
      if (t.fee > max) {
        max = t.fee;
      }
    }
    return max;
  }

  private totalFee(): number {
    let sum = 0;
    for (const t of this.trends) {
      sum += t.fee;
    }
    return sum;
  }

  private avgFee(): number {
    if (this.trends.length === 0) {
      return 0;
    }
    return Math.round(this.totalFee() / this.trends.length * 100) / 100;
  }

  private latestTrend(): MonthTrend | null {
    if (this.trends.length === 0) {
      return null;
    }
    return this.trends[this.trends.length - 1];
  }

  private prevTrend(): MonthTrend | null {
    if (this.trends.length < 2) {
      return null;
    }
    return this.trends[this.trends.length - 2];
  }

  // ─── 柱体 ───

  private debtBarHeight(t: MonthTrend): number {
    const max = this.maxDebtTotal();
    if (max <= 0) {
      return 8;
    }
    const h = Math.round(t.debtTotal / max * CHART_HEIGHT);
    return h < 8 ? 8 : h;
  }

  private feeBarHeight(t: MonthTrend): number {
    const max = this.maxFee();
    if (max <= 0) {
      return 8;
    }
    const h = Math.round(t.fee / max * CHART_HEIGHT);
    return h < 8 ? 8 : h;
  }

  private shortLabel(month: string): string {
    if (month.length >= 7) {
      return month.substring(2, 4) + '.' + month.substring(5, 7);
    }
    return month;
  }

  /** 环比变化描述（最新月 vs 上月） */
  private debtDeltaText(): string {
    const latest = this.latestTrend();
    const prev = this.prevTrend();
    if (latest === null || prev === null) {
      return '—';
    }
    const delta = latest.debtTotal - prev.debtTotal;
    if (prev.debtTotal <= 0) {
      return delta > 0 ? '↑ 新增' : '持平';
    }
    const percent = Math.round(Math.abs(delta) / prev.debtTotal * 1000) / 10;
    if (delta > 0) {
      return '↑ ' + percent + '%';
    }
    if (delta < 0) {
      return '↓ ' + percent + '%';
    }
    return '持平';
  }

  build() {
    NavDestination() {
      Column() {
        // 自定义标题栏（统一浅色，避免系统标题栏跟随深色模式产生色差）
        Row() {
          Text('←')
            .fontSize(20)
            .fontColor(TEXT_MAIN)
            .padding({ right: 8 })
            .onClick(() => {
              this.pathStack.pop(true);
            })
          Text('负债趋势')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_MAIN)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })

        Scroll() {
        Column({ space: 12 }) {
          // ─── 概览卡（渐变） ───
          Column({ space: 16 }) {
            Row() {
              Text('趋势概览')
                .fontSize(13)
                .fontColor('#B3FFFFFF')
              Blank()
              Text('共 ' + this.trends.length + ' 个月')
                .fontSize(12)
                .fontColor('#B3FFFFFF')
            }
            .width('100%')

            Row() {
              Column({ space: 4 }) {
                Text('最新月负债')
                  .fontSize(12)
                  .fontColor('#B3FFFFFF')
                Text('¥ ' + formatAmount(this.latestTrend()?.debtTotal ?? 0))
                  .fontSize(30)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Column({ space: 4 }) {
                Text('较上月')
                  .fontSize(11)
                  .fontColor('#B3FFFFFF')
                Text(this.debtDeltaText())
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .backgroundColor('#26FFFFFF')
                  .borderRadius(10)
                  .padding({ left: 10, right: 10, top: 3, bottom: 3 })
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')

            Row()
              .width('100%')
              .height(1)
              .backgroundColor('#1FFFFFFF')

            Row() {
              Column({ space: 4 }) {
                Text('月均负债')
                  .fontSize(11)
                  .fontColor('#B3FFFFFF')
                Text('¥ ' + formatAmount(this.avgDebtTotal()))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Column({ space: 4 }) {
                Text('累计利息')
                  .fontSize(11)
                  .fontColor('#B3FFFFFF')
                Text('¥ ' + formatAmount(this.totalFee()))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .alignItems(HorizontalAlign.Start)

              Blank()

              Column({ space: 4 }) {
                Text('月均利息')
                  .fontSize(11)
                  .fontColor('#B3FFFFFF')
                Text('¥ ' + formatAmount(this.avgFee()))
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
              }
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
          }
          .width('100%')
          .padding(18)
          .borderRadius(20)
          .linearGradient({
            angle: 135,
            colors: [['#E84A3F', 0], ['#B3271E', 1]]
          })
          .shadow({ radius: 16, color: '#33D93025', offsetX: 0, offsetY: 6 })

          // ─── 每月负债趋势 ───
          Column({ space: 14 }) {
            Row() {
              Row({ space: 6 }) {
                Column()
                  .width(8)
                  .height(8)
                  .borderRadius(4)
                  .backgroundColor(COLOR_DEBT)
                Text('每月负债趋势')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT_MAIN)
              }
              .alignItems(VerticalAlign.Center)

              Blank()

              Text('平均 ¥ ' + formatAmount(this.avgDebtTotal()))
                .fontSize(12)
                .fontColor(TEXT_SUB)
            }
            .width('100%')

            if (this.trends.length === 0) {
              Text('暂无负债数据')
                .fontSize(14)
                .fontColor(TEXT_SUB)
                .padding({ top: 16, bottom: 16 })
                .width('100%')
                .textAlign(TextAlign.Center)
            } else {
              Scroll() {
                Row({ space: 14 }) {
                  ForEach(this.trends, (t: MonthTrend) => {
                    Column({ space: 6 }) {
                      Text('¥' + formatAmount(t.debtTotal))
                        .fontSize(10)
                        .fontWeight(t.debtTotal === this.maxDebtTotal() ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(t.debtTotal === this.maxDebtTotal() ? COLOR_DEBT : TEXT_SUB)
                        .maxLines(1)

                      Stack({ alignContent: Alignment.Bottom }) {
                        Column()
                          .width('100%')
                          .height(CHART_HEIGHT)
                          .borderRadius(8)
                          .backgroundColor(INPUT_BG)
                        Column()
                          .width('100%')
                          .height(this.debtBarHeight(t))
                          .borderRadius(8)
                          .linearGradient({
                            angle: 180,
                            colors: t.debtTotal === this.maxDebtTotal()
                              ? [['#EE6C5F', 0], ['#D93025', 1]]
                              : [['#F4B6B0', 0], [COLOR_DEBT, 1]]
                          })
                      }
                      .width(BAR_WIDTH)
                      .height(CHART_HEIGHT)

                      Text(this.shortLabel(t.month))
                        .fontSize(10)
                        .fontWeight(t.debtTotal === this.maxDebtTotal() ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(t.debtTotal === this.maxDebtTotal() ? TEXT_MAIN : TEXT_SUB)
                    }
                    .alignItems(HorizontalAlign.Center)
                  }, (t: MonthTrend) => t.month)
                }
                .alignItems(VerticalAlign.Bottom)
                .padding({ top: 4, bottom: 4 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')

              Row() {
                Text('最高 ¥ ' + formatAmount(this.maxDebtTotal()))
                  .fontSize(11)
                  .fontColor(COLOR_DEBT)
                Blank()
                Text('最低 ¥ ' + formatAmount(this.minDebtTotal()))
                  .fontSize(11)
                  .fontColor(TEXT_SUB)
              }
              .width('100%')
              .padding({ top: 2 })
            }
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .backgroundColor(CARD_BG)

          // ─── 每月利息趋势 ───
          Column({ space: 14 }) {
            Row() {
              Row({ space: 6 }) {
                Column()
                  .width(8)
                  .height(8)
                  .borderRadius(4)
                  .backgroundColor(COLOR_REMAIN)
                Text('每月利息趋势')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT_MAIN)
              }
              .alignItems(VerticalAlign.Center)

              Blank()

              Text('累计 ¥ ' + formatAmount(this.totalFee()))
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_REMAIN)
            }
            .width('100%')

            if (this.trends.length === 0) {
              Text('暂无利息数据')
                .fontSize(14)
                .fontColor(TEXT_SUB)
                .padding({ top: 16, bottom: 16 })
                .width('100%')
                .textAlign(TextAlign.Center)
            } else {
              Scroll() {
                Row({ space: 14 }) {
                  ForEach(this.trends, (t: MonthTrend) => {
                    Column({ space: 6 }) {
                      Text('¥' + formatAmount(t.fee))
                        .fontSize(10)
                        .fontWeight(t.fee === this.maxFee() && t.fee > 0 ? FontWeight.Bold : FontWeight.Normal)
                        .fontColor(t.fee === this.maxFee() && t.fee > 0 ? COLOR_REMAIN : TEXT_SUB)
                        .maxLines(1)

                      Stack({ alignContent: Alignment.Bottom }) {
                        Column()
                          .width('100%')
                          .height(CHART_HEIGHT)
                          .borderRadius(8)
                          .backgroundColor(INPUT_BG)
                        Column()
                          .width('100%')
                          .height(this.feeBarHeight(t))
                          .borderRadius(8)
                          .linearGradient({
                            angle: 180,
                            colors: t.fee === this.maxFee() && t.fee > 0
                              ? [['#FFAB7A', 0], ['#FF7A45', 1]]
                              : [['#FFD3B5', 0], ['#FFB184', 1]]
                          })
                      }
                      .width(BAR_WIDTH)
                      .height(CHART_HEIGHT)

                      Text(this.shortLabel(t.month))
                        .fontSize(10)
                        .fontColor(TEXT_SUB)
                    }
                    .alignItems(HorizontalAlign.Center)
                  }, (t: MonthTrend) => t.month)
                }
                .alignItems(VerticalAlign.Bottom)
                .padding({ top: 4, bottom: 4 })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')

              Row() {
                Text('月均 ¥ ' + formatAmount(this.avgFee()))
                  .fontSize(11)
                  .fontColor(TEXT_SUB)
                Blank()
                Text('峰值 ¥ ' + formatAmount(this.maxFee()))
                  .fontSize(11)
                  .fontColor(COLOR_REMAIN)
              }
              .width('100%')
              .padding({ top: 2 })
            }
          }
          .width('100%')
          .padding(16)
          .borderRadius(20)
          .backgroundColor(CARD_BG)
        }
        .width('100%')
        .padding(12)
        .constraintSize({ minHeight: '100%' })
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Fade)
      .width('100%')
      .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(PAGE_BG)
    }
    .hideTitleBar(true)
    .onReady((ctx: NavDestinationContext) => {
      this.pathStack = ctx.pathStack;
      this.loadTrends();
    })
  }
}
