import { CreditCard, DebtItem, formatAmount, currentMonth, monthLabel } from '../model/DebtModels';
import { DebtDb } from '../database/DebtDb';
import { BusinessError } from '@kit.BasicServicesKit';
import { DebtDetailBuilder } from './DebtDetailPage';
import { CreditCardPage } from './CreditCardPage';
import { AppColors } from '../common/Colors';
import { ErrorHandler } from '../common/ErrorHandler';
import { Validators } from '../common/Validators';
import { ListDataSource } from '../common/ListDataSource';

@Builder
export function CreditCardPageBuilder() {
  NavDestination() {
    CreditCardPage()
  }
  .title('借贷平台管理')
  .hideTitleBar(true)
}

const PAGE_BG: string = AppColors.PAGE_BG;
const CARD_BG: string = AppColors.CARD_BG;
const TEXT_MAIN: string = AppColors.TEXT_MAIN;
const TEXT_SUB: string = AppColors.TEXT_SUB;
const COLOR_DEBT: string = AppColors.COLOR_DEBT;
const COLOR_REMAIN: string = AppColors.COLOR_REMAIN;
const COLOR_REPAID: string = AppColors.COLOR_REPAID;
const COLOR_PRIMARY: string = AppColors.COLOR_PRIMARY;

@Entry
@Component
struct Index {
  @State debtList: DebtItem[] = [];
  @State cards: CreditCard[] = [];
  @State totalFee: number = 0;
  @State showAddSheet: boolean = false;
  @State sheetBillingMonth: string = currentMonth();
  @State dataMonths: string[] = [];
  @State monthDataSource: ListDataSource<string> = new ListDataSource<string>([]);
  @Provide('navPathStack') pathStack: NavPathStack = new NavPathStack();
  private db: DebtDb = DebtDb.getInstance();

  aboutToAppear(): void {
    this.db.init(getContext(this))
      .then(() => {
        this.refreshDebts();
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '数据库初始化失败'));
      });
  }

  private refreshDebts(): void {
    this.db.listDebts()
      .then((list: DebtItem[]) => {
        this.debtList = list;
        this.monthDataSource.setData(this.groupedMonths());
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '数据加载失败'));
      });
    this.db.listCreditCards()
      .then((cards: CreditCard[]) => {
        this.cards = cards;
      })
      .catch((_e: BusinessError) => {
        ErrorHandler.log(_e, 'listCreditCards');
      });
    this.db.getTotalFee()
      .then((fee: number) => {
        this.totalFee = fee;
      })
      .catch((error: BusinessError) => {
        ErrorHandler.log(error, 'getTotalFee');
        this.totalFee = 0;
      });
  }

  private latestMonth(): string {
    let m = '';
    for (const d of this.debtList) {
      if (d.billingMonth > m) {
        m = d.billingMonth;
      }
    }
    return m;
  }

  private latestMonthDebts(): DebtItem[] {
    const lm = this.latestMonth();
    if (lm === '') {
      return [];
    }
    return this.debtList.filter(d => d.billingMonth === lm);
  }

  private monthTotalDebt(): number {
    let sum = 0;
    for (const d of this.latestMonthDebts()) {
      sum += d.totalAmount;
    }
    return sum;
  }

  private monthTotalRepaid(): number {
    let sum = 0;
    for (const d of this.latestMonthDebts()) {
      sum += d.repaidAmount;
    }
    return sum;
  }

  private monthRemaining(): number {
    const remaining = this.monthTotalDebt() - this.monthTotalRepaid();
    return remaining > 0 ? Math.round(remaining * 100) / 100 : 0;
  }

  private monthDebtAmount(month: string): number {
    let sum = 0;
    for (const d of this.debtList) {
      if (d.billingMonth === month) {
        sum += d.totalAmount;
      }
    }
    return sum;
  }

  private groupedMonths(): string[] {
    const months = new Set<string>();
    for (const d of this.debtList) {
      if (d.billingMonth !== '') {
        months.add(d.billingMonth);
      }
    }
    const sorted = Array.from(months).sort().reverse();
    return sorted;
  }

  private onMonthClick(month: string): void {
    const debts = this.debtList.filter(d => d.billingMonth === month);
    if (debts.length > 0) {
      this.pathStack.pushPathByName('debtDetail', debts[0].id, (popInfo: PopInfo) => {
        this.refreshDebts();
      });
    }
  }

  // ─── 月份左滑删除 ───

  @Builder
  monthDeleteButton(month: string) {
    Button('删除')
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor('#FFFFFF')
      .backgroundColor('#D93025')
      .borderRadius(12)
      .height(44)
      .width(64)
      .margin({ left: 8 })
      .onClick(() => {
        this.confirmDeleteMonth(month);
      })
  }

  private confirmDeleteMonth(month: string): void {
    AlertDialog.show({
      title: '删除月份数据',
      message: `确定删除${monthLabel(month)}的所有负债和还款记录吗？删除后不可恢复`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D93025',
        action: () => {
          this.doDeleteMonth(month);
        }
      }
    });
  }

  private doDeleteMonth(month: string): void {
    this.db.deleteMonthData(month)
      .then((ok: boolean) => {
        if (ok) {
          this.showToast('已删除' + monthLabel(month) + '的所有数据');
          this.refreshDebts();
        } else {
          this.showToast('删除失败，请重试');
        }
      });
  }

  // 生成可选月份列表：24个月前 ~ 当前月+1
  private availableMonths(): string[] {
    const months: string[] = [];
    const now = new Date();
    const start = new Date(now.getFullYear(), now.getMonth() - 24, 1);
    const end = new Date(now.getFullYear(), now.getMonth() + 1, 1);
    const cur = new Date(start);
    while (cur <= end) {
      const y = cur.getFullYear();
      const m = cur.getMonth() + 1;
      months.push(`${y}-${m < 10 ? '0' + m : m}`);
      cur.setMonth(cur.getMonth() + 1);
    }
    return months;
  }

  private openAddSheet(): void {
    const months = this.availableMonths();
    this.sheetBillingMonth = months.includes(currentMonth()) ? currentMonth() : months[months.length - 1];
    // 加载有数据的历史月份（供"复制月份"可选项使用）
    this.db.getMonthsWithDebts()
      .then((list: string[]) => {
        this.dataMonths = list;
      })
      .catch((_e: BusinessError) => {
        this.dataMonths = [];
      });
    this.showAddSheet = true;
  }

  // 可复制的历史月份（排除当前所选目标月）
  private copySourceMonths(): string[] {
    return this.dataMonths.filter(m => m !== this.sheetBillingMonth);
  }

  // 选择要复制的月份（可选项，非必填）
  private openCopyMonthPicker(): void {
    const sources = this.copySourceMonths();
    if (sources.length === 0) {
      this.showToast('暂无可复制的历史月份');
      return;
    }
    const labels: string[] = [];
    for (const m of sources) {
      labels.push(monthLabel(m));
    }
    TextPickerDialog.show({
      range: labels,
      selected: 0,
      onAccept: (value: TextPickerResult) => {
        const idx = value.index as number;
        if (idx >= 0 && idx < sources.length) {
          this.confirmCopyMonth(sources[idx]);
        }
      }
    });
  }

  // 确认复制所选月份的负债到所选目标月
  private confirmCopyMonth(month: string): void {
    this.db.getDebtsByMonth(month)
      .then((list: DebtItem[]) => {
        if (list.length === 0) {
          this.showToast(monthLabel(month) + '暂无负债记录，无法复制');
          return;
        }
        let total = 0;
        for (const d of list) {
          total += d.totalAmount;
        }
        AlertDialog.show({
          title: '复制月份负债',
          message: `将${monthLabel(month)}的 ${list.length} 条负债（共 ¥ ${formatAmount(total)}）复制到${monthLabel(this.sheetBillingMonth)}吗？`,
          primaryButton: {
            value: '取消',
            action: () => {
            }
          },
          secondaryButton: {
            value: '复制',
            fontColor: COLOR_PRIMARY,
            action: () => {
              this.doCopyMonthDebts(list);
            }
          }
        });
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '查询负债失败'));
      });
  }

  private async doCopyMonthDebts(list: DebtItem[]): Promise<void> {
    let inserted = 0;
    for (const d of list) {
      const rowId = await this.db.insertDebt(d.name, d.type, d.totalAmount, d.remark,
        this.sheetBillingMonth, d.cardId);
      if (rowId > 0) {
        inserted++;
      }
    }
    if (inserted > 0) {
      this.showToast('已复制 ' + inserted + ' 条负债到' + monthLabel(this.sheetBillingMonth));
      this.showAddSheet = false;
      this.pathStack.pushPathByName('debtDetail', this.sheetBillingMonth, (popInfo: PopInfo) => {
        this.refreshDebts();
      });
    } else {
      this.showToast('复制失败，请重试');
    }
  }

  // 保存：进入所选月份页面，在页面中添加负债或复制历史月份
  private saveDebt(): void {
    if (!Validators.isValidMonth(this.sheetBillingMonth)) {
      this.showToast('请选择有效的月份');
      return;
    }
    this.showAddSheet = false;
    this.pathStack.pushPathByName('debtDetail', this.sheetBillingMonth, (popInfo: PopInfo) => {
      this.refreshDebts();
    });
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  build() {
    Navigation(this.pathStack) {
      Stack() {
        // ─── 内容区域 ───
        Column() {
          // 标题栏
          Row() {
            Text('还款宝')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT_MAIN)
            Blank()
            Text('借贷平台管理')
              .fontSize(14)
              .fontColor(COLOR_PRIMARY)
              .onClick(() => {
                this.pathStack.pushPathByName('creditCard', null);
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 8 })

          // 统计卡片
          Column({ space: 10 }) {
            Text('待还款总额')
              .fontSize(13)
              .fontColor(TEXT_SUB)
            Text('¥ ' + formatAmount(this.monthRemaining()))
              .fontSize(34)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_DEBT)
            Row() {
              Text('总负债 ¥ ' + formatAmount(this.monthTotalDebt()))
                .fontSize(13)
                .fontColor(TEXT_SUB)
              Blank()
              Text('已还款 ¥ ' + formatAmount(this.monthTotalRepaid()))
                .fontSize(13)
                .fontColor(TEXT_SUB)
            }
            .width('100%')
            Text('总利息 ¥ ' + formatAmount(this.totalFee))
              .fontSize(13)
              .fontColor(COLOR_REMAIN)
              .width('100%')

            Text('查看每月负债与利息趋势 ›')
              .fontSize(13)
              .fontColor(AppColors.COLOR_PRIMARY)
              .width('100%')
              .margin({ top: 2 })
              .onClick(() => {
                this.pathStack.pushPathByName('trend', null, (popInfo: PopInfo) => {
                  this.refreshDebts();
                });
              })
          }
          .width('92%')
          .padding(16)
          .borderRadius(16)
          .backgroundColor(CARD_BG)
          .margin({ top: 4, bottom: 12 })

          // 月份列表
          if (this.debtList.length === 0) {
            Column() {
              Text('暂无负债记录')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(TEXT_SUB)
              Text('点击下方按钮，记录当月负债')
                .fontSize(13)
                .fontColor(TEXT_SUB)
                .margin({ top: 8 })
            }
            .layoutWeight(1)
            .width('100%')
            .justifyContent(FlexAlign.Center)
          } else {
            List({ space: 12 }) {
              LazyForEach(this.monthDataSource, (month: string) => {
                ListItem() {
                  Row() {
                    Text(monthLabel(month))
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(TEXT_MAIN)
                    Blank()
                    Text('¥ ' + formatAmount(this.monthDebtAmount(month)))
                      .fontSize(16)
                      .fontColor(COLOR_DEBT)
                  }
                  .width('100%')
                  .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                  .borderRadius(14)
                  .backgroundColor(CARD_BG)
                  .onClick(() => {
                    this.onMonthClick(month);
                  })
                }
                .swipeAction({ end: this.monthDeleteButton(month) })
              }, (month: string) => month)
            }
            .layoutWeight(1)
            .width('100%')
            .padding({ left: 12, right: 12, top: 4 })
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .height('100%')
        .padding({ bottom: 76 })

        // ─── 底部「记录负债」按钮 ───
        Row() {
          Button('＋ 记录负债')
            .width('92%')
            .height(48)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .backgroundColor(COLOR_PRIMARY)
            .borderRadius(24)
            .onClick(() => {
              this.openAddSheet();
            })
        }
        .width('100%')
        .position({ bottom: 0 })
        .padding({ top: 8, bottom: 14 })
        .justifyContent(FlexAlign.Center)
        .backgroundColor(PAGE_BG)

        // ─── 记录负债弹窗（叠加在主页面上） ───
        if (this.showAddSheet) {
          Stack({ alignContent: Alignment.Bottom }) {
            // 半透明遮罩
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#60000000')
              .onClick(() => {
                this.showAddSheet = false;
              })

            // 底部弹出式表单
            Column() {
              // 拖拽指示条
              Row()
                .width(36)
                .height(4)
                .borderRadius(2)
                .backgroundColor('#E0E0E0')
                .margin({ top: 12, bottom: 4 })

              // 标题
              Row() {
                Text('记录负债')
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT_MAIN)
                Blank()
                Text('✕')
                  .fontSize(20)
                  .fontColor(TEXT_SUB)
                  .onClick(() => {
                    this.showAddSheet = false;
                  })
              }
              .width('100%')
              .padding({ left: 20, right: 20, bottom: 16 })

              // 可滚动内容区（月份选择）
              Scroll() {
                Column() {
                  // 月份选择
                  Column({ space: 8 }) {
                    Text('选择月份')
                      .fontSize(14)
                      .fontColor(TEXT_SUB)
                      .width('100%')

                    Row() {
                      Text(monthLabel(this.sheetBillingMonth))
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(TEXT_MAIN)
                      Blank()
                      Text('切换 ▼')
                        .fontSize(14)
                        .fontColor(COLOR_PRIMARY)
                    }
                    .width('100%')
                    .height(48)
                    .padding({ left: 16, right: 16 })
                    .borderRadius(12)
                    .backgroundColor('#F5F5F5')
                    .onClick(() => {
                      const months = this.availableMonths();
                      const idx = months.indexOf(this.sheetBillingMonth);
                      TextPickerDialog.show({
                        range: months,
                        selected: idx >= 0 ? idx : months.length - 1,
                        onAccept: (value: TextPickerResult) => {
                          this.sheetBillingMonth = value.value as string;
                        }
                      });
                    })

                    // 所选月份已有负债记录时提示"已存在"
                    if (this.dataMonths.includes(this.sheetBillingMonth)) {
                      Text('该月份已存在负债记录')
                        .fontSize(12)
                        .fontColor(COLOR_REMAIN)
                        .width('100%')
                        .margin({ top: 6 })
                    }

                    Text('进入后可添加各平台负债，也可一键复制历史月份')
                      .fontSize(12)
                      .fontColor(TEXT_SUB)
                      .width('100%')
                      .margin({ top: 10 })

                    // 可选：直接复制历史月份负债到所选月份（有历史数据时才显示，非必填）
                    if (this.copySourceMonths().length > 0) {
                      Button('从历史月份复制负债（可选）')
                        .fontSize(14)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(COLOR_PRIMARY)
                        .backgroundColor('#1AFF5A3C')
                        .borderRadius(20)
                        .height(40)
                        .width('100%')
                        .margin({ top: 12 })
                        .onClick(() => {
                          this.openCopyMonthPicker();
                        })
                    }
                  }
                  .width('100%')
                  .padding({ left: 20, right: 20, top: 4, bottom: 16 })
                }
                .width('100%')
              }
              .width('100%')
              .constraintSize({ maxHeight: 560 })
              .scrollBar(BarState.Off)
              .align(Alignment.Top)

              // 保存按钮
              Column() {
                Button('去添加负债')
                  .width('100%')
                  .height(48)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_PRIMARY)
                  .borderRadius(24)
                  .padding({ left: 20, right: 20 })
                  .onClick(() => {
                    this.saveDebt();
                  })
              }
              .width('100%')
              .padding({ left: 20, right: 20, bottom: 24 })
            }
            .width('100%')
            .constraintSize({ maxHeight: '85%' })
            .backgroundColor('#FFFFFF')
            .borderRadius({ topLeft: 20, topRight: 20 })
            .shadow({ radius: 20, color: '#1A000000', offsetX: 0, offsetY: -4 })
          }
          .width('100%')
          .height('100%')
        }
      }
      .height('100%')
      .width('100%')
      .backgroundColor(PAGE_BG)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    }
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
    .onNavBarStateChange((isVisible: boolean) => {
      if (isVisible) {
        this.refreshDebts();
      }
    })
  }
}
