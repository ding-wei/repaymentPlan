import { DebtItem, RepaymentItem, RepayChannel, CreditCard, DebtType, monthLabel, repayChannelName,
  formatAmount, formatPercent, toRepayChannel } from '../model/DebtModels';
import { DebtDb } from '../database/DebtDb';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppColors } from '../common/Colors';
import { ErrorHandler } from '../common/ErrorHandler';
import { Validators } from '../common/Validators';
import { ListDataSource } from '../common/ListDataSource';

const PAGE_BG: string = AppColors.PAGE_BG;
const CARD_BG: string = AppColors.CARD_BG;
const TEXT_MAIN: string = AppColors.TEXT_MAIN;
const TEXT_SUB: string = AppColors.TEXT_SUB;
const COLOR_DEBT: string = AppColors.COLOR_DEBT;
const COLOR_REPAID: string = AppColors.COLOR_REPAID;
const COLOR_REMAIN: string = AppColors.COLOR_REMAIN;
const COLOR_PRIMARY: string = AppColors.COLOR_PRIMARY;

function padNumber(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

function formatDate(date: Date): string {
  return `${date.getFullYear()}-${padNumber(date.getMonth() + 1)}-${padNumber(date.getDate())}`;
}

function todayDateString(): string {
  return formatDate(new Date());
}

@Builder
export function DebtDetailBuilder() {
  DebtDetailPage()
}

@Component
struct DebtDetailPage {
  pathStack: NavPathStack = new NavPathStack();
  @State billingMonth: string = '';
  @State debtId: number = -1;
  @State selectedDebtId: number = -1;
  @State monthDebts: DebtItem[] = [];
  @State repayList: RepaymentItem[] = [];
  @State repayDataSource: ListDataSource<RepaymentItem> = new ListDataSource<RepaymentItem>([]);
  @State cardList: CreditCard[] = [];
  @State monthFee: number = 0;
  // 有负债记录的历史月份（不含本月），供复制月份选择
  @State monthsWithData: string[] = [];

  // 记一笔还款
  @State showRepaySheet: boolean = false;
  @State repayTargetDebtId: number = -1;
  @State repayAmountInput: string = '';
  @State repayChannelSelected: number = 0;
  @State repayFeeInput: string = '';
  @State repayCreditedInput: string = '';
  @State repayDateStr: string = todayDateString();
  @State repayRemarkInput: string = '';
  @State showRepayCardSheet: boolean = false;

  // 修改欠款
  @State showEditDebtSheet: boolean = false;
  @State editDebtTargetId: number = -1;
  @State editDebtAmountInput: string = '';
  @State savingEditDebt: boolean = false;

  // 添加平台负债（当月补充：多平台批量）
  @State showAddPlatformSheet: boolean = false;
  @State addPlatformCardList: CreditCard[] = [];
  @State addPlatformSession: number = 0;
  @State savingAddPlatform: boolean = false;
  @State addSelectedCardIds: number[] = [];
  private addAmountByCard: Map<number, string> = new Map();

  // 添加负债时内联新建平台（连平台和负债一起添加）
  @State showNewPlatformInput: boolean = false;
  @State newPlatformName: string = '';
  @State newPlatformLimit: string = '';
  @State newPlatformDay: string = '';
  @State newPlatformAmount: string = '';

  // onPop 回调在 pushPathByName 场景下不触发（faqs-arkui-905），
  // 用 onShown 生命周期在页面重新显示时刷新（如从借贷平台管理返回）
  private hasShownOnce: boolean = false;

  private db: DebtDb = DebtDb.getInstance();

  // ─── 数据加载 ───

  private refreshAll(): void {
    this.db.getDebtsByMonth(this.billingMonth)
      .then((list: DebtItem[]) => {
        this.monthDebts = list;
        if (list.length === 0) {
          // 该月暂无负债：保持页面，展示空态引导添加
          this.selectedDebtId = -1;
          this.repayList = [];
          this.repayDataSource.setData([]);
          return;
        }
        if (list.find(d => d.id === this.selectedDebtId) === undefined) {
          // 选中项不存在时收起所有平台卡（默认不展开，点击卡片展开）
          this.selectedDebtId = -1;
          this.repayList = [];
          this.repayDataSource.setData([]);
        } else {
          this.loadRepayments();
        }
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '数据加载失败'));
      });
    this.db.listCreditCards()
      .then((cards: CreditCard[]) => {
        this.cardList = cards;
      })
      .catch((_e: BusinessError) => {
        ErrorHandler.log(_e, 'listCreditCards');
      });
    this.db.getMonthFee(this.billingMonth)
      .then((fee: number) => {
        this.monthFee = fee;
      })
      .catch((_e: BusinessError) => {
        ErrorHandler.log(_e, 'getMonthFee');
      });
    // 加载有负债记录的历史月份（不含本月），控制“复制月份”入口显示
    this.db.getMonthsWithDebts()
      .then((months: string[]) => {
        this.monthsWithData = months.filter(m => m !== this.billingMonth);
      })
      .catch((_e: BusinessError) => {
        ErrorHandler.log(_e, 'getMonthsWithDebts');
      });
  }

  private loadRepayments(): void {
    this.db.listRepayments(this.selectedDebtId)
      .then((list: RepaymentItem[]) => {
        this.repayList = list;
        this.repayDataSource.setData(list);
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '数据加载失败'));
      });
  }

  // ─── 工具方法 ───

  private getTargetDebt(debtId: number): DebtItem | null {
    const found = this.monthDebts.find(d => d.id === debtId);
    return found === undefined ? null : found;
  }

  private selectedDebt(): DebtItem | null {
    return this.getTargetDebt(this.selectedDebtId);
  }

  private debtPlatformName(d: DebtItem): string {
    if (d.cardId !== null) {
      const card = this.cardList.find(c => c.id === d.cardId);
      if (card !== undefined) {
        return card.name;
      }
    }
    return d.name !== '' ? d.name : '未绑定平台';
  }

  private repayTargetName(): string {
    const d = this.getTargetDebt(this.repayTargetDebtId);
    return d !== null ? this.debtPlatformName(d) : '';
  }

  private editDebtTargetName(): string {
    const d = this.getTargetDebt(this.editDebtTargetId);
    return d !== null ? this.debtPlatformName(d) : '';
  }

  private monthTotalAmount(): number {
    let sum = 0;
    for (const d of this.monthDebts) {
      sum += d.totalAmount;
    }
    return sum;
  }

  private monthRepaid(): number {
    let sum = 0;
    for (const d of this.monthDebts) {
      sum += d.repaidAmount;
    }
    return sum;
  }

  private monthRemaining(): number {
    const remaining = this.monthTotalAmount() - this.monthRepaid();
    return remaining > 0 ? Math.round(remaining * 100) / 100 : 0;
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private focusInput(key: string): void {
    this.getUIContext().getFocusController().requestFocus(key);
  }

  // ─── 选中 / 弹窗入口 ───

  private selectDebt(debtId: number): void {
    if (this.selectedDebtId === debtId) {
      return;
    }
    this.selectedDebtId = debtId;
    this.loadRepayments();
  }

  // 点击平台卡：展开/收起该平台的还款记录
  private toggleDebt(debtId: number): void {
    if (this.selectedDebtId === debtId) {
      this.selectedDebtId = -1;
      this.repayList = [];
      this.repayDataSource.setData([]);
      return;
    }
    this.selectDebt(debtId);
  }

  private openRepaySheet(debtId: number): void {
    this.selectedDebtId = debtId;
    this.repayTargetDebtId = debtId;
    this.repayAmountInput = '';
    this.repayChannelSelected = 0;
    this.repayFeeInput = '';
    this.repayCreditedInput = '';
    this.repayDateStr = todayDateString();
    this.repayRemarkInput = '';
    this.showRepaySheet = true;
  }

  private openEditDebtSheet(debtId: number): void {
    const d = this.getTargetDebt(debtId);
    if (d === null) {
      return;
    }
    this.selectedDebtId = debtId;
    this.editDebtTargetId = debtId;
    this.editDebtAmountInput = d.totalAmount.toString();
    this.showEditDebtSheet = true;
  }

  // ─── 记一笔还款 ───

  private saveRepayment(): void {
    const target = this.getTargetDebt(this.repayTargetDebtId);
    if (target === null) {
      this.showToast('请选择要还款的平台');
      this.showRepayCardSheet = true;
      return;
    }
    const channel = toRepayChannel(this.repayChannelSelected);
    if (channel === RepayChannel.POS_MACHINE) {
      // POS_MACHINE: 到账金额（必填）+ 利息支出（选填）
      const creditedAmount = Number.parseFloat(this.repayAmountInput);
      if (Number.isNaN(creditedAmount) || creditedAmount <= 0) {
        this.showToast('请输入正确的到账金额');
        this.focusInput('posSwipeInput');
        return;
      }
      let fee = 0;
      const feeText = this.repayCreditedInput.trim();
      if (feeText !== '') {
        const parsedFee = Number.parseFloat(feeText);
        if (Number.isNaN(parsedFee) || parsedFee < 0) {
          this.showToast('请输入正确的利息支出');
          this.focusInput('repayCreditedInput');
          return;
        }
        if (parsedFee > creditedAmount) {
          this.showToast('利息支出不能高于到账金额');
          this.focusInput('repayCreditedInput');
          return;
        }
        fee = parsedFee;
      }
      const item = new RepaymentItem();
      item.debtId = target.id;
      item.amount = creditedAmount;
      item.channel = channel;
      item.fee = fee;
      item.creditedAmount = creditedAmount;
      item.repayDate = this.repayDateStr;
      item.remark = this.repayRemarkInput.trim();
      item.cardId = target.cardId;
      this.db.insertRepayment(item)
        .then((rowId: number) => {
          if (rowId > 0) {
            this.showRepaySheet = false;
            this.refreshAll();
            this.showToast('还款已记录');
          } else {
            this.showToast('保存失败，请重试');
          }
        })
        .catch((error: BusinessError) => {
          this.showToast(ErrorHandler.handle(error, '保存失败，请重试'));
        });
      return;
    }
    // 非 POS_MACHINE 渠道
    const amount = Number.parseFloat(this.repayAmountInput);
    if (Number.isNaN(amount) || amount <= 0) {
      this.showToast('请输入正确的还款金额');
      this.focusInput('repayAmountInput');
      return;
    }
    const feeText = this.repayFeeInput.trim();
    let fee = 0;
    if (feeText !== '') {
      const parsedFee = Number.parseFloat(feeText);
      if (Number.isNaN(parsedFee) || parsedFee < 0) {
        this.showToast('请输入正确的手续费');
        return;
      }
      if (parsedFee > amount) {
        this.showToast('手续费不能高于还款金额');
        return;
      }
      fee = parsedFee;
    }
    const item = new RepaymentItem();
    item.debtId = target.id;
    item.amount = amount;
    item.channel = channel;
    item.fee = fee;
    item.repayDate = this.repayDateStr;
    item.remark = this.repayRemarkInput.trim();
    item.cardId = target.cardId;
    this.db.insertRepayment(item)
      .then((rowId: number) => {
        if (rowId > 0) {
          this.showRepaySheet = false;
          this.refreshAll();
          this.showToast('还款已记录');
        } else {
          this.showToast('保存失败，请重试');
        }
      })
      .catch((error: BusinessError) => {
        this.showToast(ErrorHandler.handle(error, '保存失败，请重试'));
      });
  }

  private pickRepayDate(): void {
    DatePickerDialog.show({
      selected: new Date(),
      onDateAccept: (value: Date) => {
        this.repayDateStr = formatDate(value);
      }
    });
  }

  private confirmDeleteRepayment(item: RepaymentItem): void {
    AlertDialog.show({
      title: '删除还款记录',
      message: `确定删除这条 ¥ ${formatAmount(item.amount)} 的还款记录吗？`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DEBT,
        action: () => {
          this.db.deleteRepayment(item.id)
            .then(() => {
              this.refreshAll();
              this.showToast('已删除');
            })
            .catch((error: BusinessError) => {
              this.showToast(ErrorHandler.handle(error, '删除失败'));
            });
        }
      }
    });
  }

  // ─── 修改欠款 ───

  private saveEditDebt(): void {
    if (this.savingEditDebt) {
      return;
    }
    const target = this.getTargetDebt(this.editDebtTargetId);
    if (target === null) {
      this.showToast('请选择要修改的平台');
      this.showEditDebtSheet = false;
      return;
    }
    const amount = Number.parseFloat(this.editDebtAmountInput);
    if (Number.isNaN(amount) || amount <= 0) {
      this.showToast('请输入正确的欠款金额');
      this.focusInput('editDebtInput');
      return;
    }
    if (!Validators.isValidAmount(amount)) {
      this.showToast('欠款金额超出限制');
      return;
    }
    this.savingEditDebt = true;
    this.db.updateDebt(target.id, amount, target.name, target.remark, target.billingMonth, target.cardId)
      .then(() => {
        this.savingEditDebt = false;
        this.showEditDebtSheet = false;
        this.refreshAll();
        this.showToast('欠款已修改为 ¥ ' + formatAmount(amount));
      })
      .catch((error: BusinessError) => {
        this.savingEditDebt = false;
        this.showToast(ErrorHandler.handle(error, '修改失败，请重试'));
      });
  }

  // ─── 删除平台负债 ───

  private confirmDeleteDebt(d: DebtItem): void {
    AlertDialog.show({
      title: '删除平台负债',
      message: `确定删除「${this.debtPlatformName(d)}」的本月负债及其全部还款记录吗？`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DEBT,
        action: () => {
          this.db.deleteDebt(d.id)
            .then(() => {
              this.showToast('已删除');
              this.refreshAll();
            })
            .catch((error: BusinessError) => {
              this.showToast(ErrorHandler.handle(error, '删除失败'));
            });
        }
      }
    });
  }

  // ─── 复制历史月份负债到本月 ───

  // 弹出月份选择器，选择要复制的月份
  private copyFromMonthPicker(): void {
    const labels: string[] = [];
    for (const m of this.monthsWithData) {
      labels.push(monthLabel(m));
    }
    TextPickerDialog.show({
      range: labels,
      selected: 0,
      onAccept: (value: TextPickerResult) => {
        const idx = value.index as number;
        if (idx >= 0 && idx < this.monthsWithData.length) {
          this.confirmCopyMonth(this.monthsWithData[idx]);
        }
      }
    });
  }

  // 确认复制所选月份的负债到本月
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
          message: `将${monthLabel(month)}的 ${list.length} 条负债（共 ¥ ${formatAmount(total)}）复制到本月吗？`,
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
        this.billingMonth, d.cardId);
      if (rowId > 0) {
        inserted++;
      }
    }
    if (inserted > 0) {
      this.showToast('已复制 ' + inserted + ' 条负债到本月');
      this.refreshAll();
    } else {
      this.showToast('复制失败，请重试');
    }
  }

  // ─── 添加平台负债（当月补充） ───

  private isPlatformRecorded(cardId: number): boolean {
    return this.monthDebts.some(d => d.cardId !== null && d.cardId === cardId);
  }

  private unrecordedCards(): CreditCard[] {
    return this.cardList.filter(c => !this.isPlatformRecorded(c.id));
  }

  private isCardSelected(cardId: number): boolean {
    return this.addSelectedCardIds.indexOf(cardId) >= 0;
  }

  private toggleAddCardSelected(cardId: number): void {
    const idx = this.addSelectedCardIds.indexOf(cardId);
    const next = this.addSelectedCardIds.slice();
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      next.push(cardId);
    }
    this.addSelectedCardIds = next;
  }

  private openAddPlatformSheet(): void {
    // 添加负债必须选择平台：没有可选平台时自动前往借贷平台管理
    if (this.cardList.length === 0) {
      this.showToast('请先添加借贷平台');
      this.pathStack.pushPathByName('creditCard', null, (popInfo: PopInfo) => {
        this.refreshAll();
      });
      return;
    }
    this.addAmountByCard.clear();
    this.addSelectedCardIds = [];
    this.addPlatformSession++;
    this.addPlatformCardList = this.unrecordedCards().slice();
    this.newPlatformName = '';
    this.newPlatformLimit = '';
    this.newPlatformDay = '';
    this.newPlatformAmount = '';
    this.showNewPlatformInput = false;
    this.showAddPlatformSheet = true;
  }

  // 批量保存：填写了金额的平台各创建一条负债记录；内联新建平台时连平台一起添加
  private async saveAddPlatformDebt(): Promise<void> {
    if (this.savingAddPlatform) {
      return;
    }
    const pendingCards: CreditCard[] = [];
    for (const card of this.addPlatformCardList) {
      if (!this.isCardSelected(card.id)) {
        continue;
      }
      const raw = (this.addAmountByCard.get(card.id) ?? '').trim();
      if (raw === '') {
        continue;
      }
      const amount = Number.parseFloat(raw);
      if (Number.isNaN(amount) || amount <= 0) {
        this.showToast('请输入「' + card.name + '」正确的欠款金额');
        return;
      }
      if (!Validators.isValidAmount(amount)) {
        this.showToast('「' + card.name + '」欠款金额超出限制');
        return;
      }
      pendingCards.push(card);
    }
    // 内联新建平台（连平台和负债一起添加）；表单展开但未填名称视为放弃新建，不阻断已选平台保存
    let newPlatformOk = false;
    const newName = this.newPlatformName.trim();
    if (this.showNewPlatformInput && newName !== '') {
      if (this.cardList.some(c => c.name === newName)) {
        this.showToast('平台「' + newName + '」已存在');
        return;
      }
      const newAmount = Number.parseFloat(this.newPlatformAmount);
      if (Number.isNaN(newAmount) || newAmount <= 0) {
        this.showToast('请输入新平台的欠款金额');
        return;
      }
      if (!Validators.isValidAmount(newAmount)) {
        this.showToast('新平台欠款金额超出限制');
        return;
      }
      newPlatformOk = true;
    }
    if (pendingCards.length === 0 && !newPlatformOk) {
      this.showToast('请先点选借贷平台并填写金额，或新建平台');
      return;
    }
    this.savingAddPlatform = true;
    let inserted = 0;
    let firstId = -1;
    for (const card of pendingCards) {
      const amount = Number.parseFloat((this.addAmountByCard.get(card.id) ?? '0'));
      const rowId = await this.db.insertDebt(card.name, DebtType.OTHER, amount, '', this.billingMonth, card.id);
      if (rowId > 0) {
        inserted++;
        if (firstId < 0) {
          firstId = rowId;
        }
      }
    }
    if (newPlatformOk) {
      const limit = Number.parseFloat(this.newPlatformLimit);
      const day = Number.parseInt(this.newPlatformDay, 10);
      const cardId = await this.db.insertCreditCard(newName,
        Number.isNaN(limit) || limit <= 0 ? 0 : limit,
        Number.isNaN(day) || day < 1 || day > 28 ? 1 : day);
      if (cardId > 0) {
        const amount = Number.parseFloat(this.newPlatformAmount);
        const rowId = await this.db.insertDebt(newName, DebtType.OTHER, amount, '', this.billingMonth, cardId);
        if (rowId > 0) {
          inserted++;
          if (firstId < 0) {
            firstId = rowId;
          }
        }
      }
    }
    this.savingAddPlatform = false;
    if (inserted > 0) {
      if (firstId > 0) {
        this.selectedDebtId = firstId;
      }
      this.showAddPlatformSheet = false;
      this.refreshAll();
      this.showToast('已记录 ' + inserted + ' 条负债');
    } else {
      this.showToast('保存失败，请重试');
    }
  }

  // ─── Builders ───

  @Builder
  repayCardPicker() {
    Column({ space: 8 }) {
      Text('选择要还款的平台')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_MAIN)
        .width('100%')
        .padding({ bottom: 8 })
      ForEach(this.monthDebts, (d: DebtItem) => {
        Row() {
          Column({ space: 2 }) {
            Text('💳 ' + this.debtPlatformName(d))
              .fontSize(15)
              .fontColor(TEXT_MAIN)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '70%' })
            Text('欠款 ¥ ' + formatAmount(d.totalAmount) + ' · 剩余 ¥ ' + formatAmount(d.getRemaining()))
              .fontSize(12)
              .fontColor(TEXT_SUB)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Blank()
          if (this.repayTargetDebtId === d.id) {
            Text('✓')
              .fontSize(16)
              .fontColor(COLOR_PRIMARY)
              .fontWeight(FontWeight.Bold)
          }
        }
        .width('100%')
        .padding({ top: 10, bottom: 10, left: 14, right: 14 })
        .borderRadius(10)
        .backgroundColor('#F5F5F5')
        .onClick(() => {
          this.repayTargetDebtId = d.id;
          this.selectDebt(d.id);
          this.showRepayCardSheet = false;
        })
      }, (d: DebtItem) => d.id.toString())
    }
    .padding(20)
    .width('100%')
  }

  @Builder
  addRepayBuilder() {
    Column({ space: 14 }) {
      // 还款平台（必填）
      Row() {
        Text(this.repayTargetName() !== ''
          ? '💳 ' + this.repayTargetName()
          : '请选择要还款的平台（必填）')
          .fontSize(15)
          .fontColor(this.repayTargetName() !== '' ? TEXT_MAIN : COLOR_REMAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '75%' })
        Blank()
        Text('›')
          .fontSize(18)
          .fontColor(TEXT_SUB)
      }
      .width('100%')
      .height(46)
      .padding({ left: 14, right: 14 })
      .backgroundColor('#0D000000')
      .borderRadius(10)
      .onClick(() => {
        this.showRepayCardSheet = true;
      })

      // POS_MACHINE 渠道显示到账金额+利息支出，其他渠道显示还款金额+手续费
      if (this.repayChannelSelected === RepayChannel.POS_MACHINE) {
        Text('到账金额（元）')
          .fontSize(15)
          .fontColor(TEXT_MAIN)
        TextInput({ placeholder: '实际冲抵欠款的金额', text: this.repayAmountInput })
          .type(InputType.NUMBER_DECIMAL)
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .placeholderFont({ size: 15 })
          .placeholderColor(AppColors.PLACEHOLDER)
          .height(46)
          .backgroundColor('#0D000000')
          .borderRadius(10)
          .id('posSwipeInput')
          .onChange((value: string) => {
            this.repayAmountInput = value;
          })
      } else {
        Text('还款金额（元）')
          .fontSize(15)
          .fontColor(TEXT_MAIN)
        TextInput({ placeholder: '还款金额', text: this.repayAmountInput })
          .type(InputType.NUMBER_DECIMAL)
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .placeholderFont({ size: 15 })
          .placeholderColor(AppColors.PLACEHOLDER)
          .height(46)
          .backgroundColor('#0D000000')
          .borderRadius(10)
          .id('repayAmountInput')
          .onChange((value: string) => {
            this.repayAmountInput = value;
          })
      }

      Row({ space: 10 }) {
        Text('渠道')
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .width(44)
        Select([
          { value: '刷卡机' },
          { value: '银行APP' },
          { value: '支付宝/微信' },
          { value: '自动扣款' },
          { value: '其他渠道' }
        ])
          .selected(this.repayChannelSelected)
          .value(repayChannelName(toRepayChannel(this.repayChannelSelected)))
          .font({ size: 15 })
          .fontColor(TEXT_MAIN)
          .backgroundColor('#0D000000')
          .borderRadius(10)
          .layoutWeight(1)
          .onSelect((index: number) => {
            this.repayChannelSelected = index;
            // 切换渠道时清空输入
            this.repayAmountInput = '';
            this.repayFeeInput = '';
            this.repayCreditedInput = '';
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Text('日期')
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .width(44)
        Text(this.repayDateStr)
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .height(46)
          .backgroundColor('#0D000000')
          .borderRadius(10)
          .padding({ left: 12, right: 12 })
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.pickRepayDate();
          })
        if (this.repayChannelSelected === RepayChannel.POS_MACHINE) {
          Text('利息支出')
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .margin({ left: 8 })
          TextInput({ placeholder: '选填', text: this.repayCreditedInput })
            .type(InputType.NUMBER_DECIMAL)
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .placeholderFont({ size: 15 })
            .placeholderColor(AppColors.PLACEHOLDER)
            .height(46)
            .backgroundColor('#0D000000')
            .borderRadius(10)
            .id('repayCreditedInput')
            .layoutWeight(1)
            .onChange((value: string) => {
              this.repayCreditedInput = value;
            })
        } else {
          Text('手续费')
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .margin({ left: 8 })
          TextInput({ placeholder: '选填', text: this.repayFeeInput })
            .type(InputType.NUMBER_DECIMAL)
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .placeholderFont({ size: 15 })
            .placeholderColor(AppColors.PLACEHOLDER)
            .height(46)
            .backgroundColor('#0D000000')
            .borderRadius(10)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.repayFeeInput = value;
            })
        }
      }
      .width('100%')

      TextArea({ placeholder: '备注（选填），如刷卡机商户、批次号等', text: this.repayRemarkInput })
        .fontSize(15)
        .fontColor(TEXT_MAIN)
        .placeholderFont({ size: 15 })
        .placeholderColor(AppColors.PLACEHOLDER)
        .height(76)
        .backgroundColor('#0D000000')
        .borderRadius(10)
        .onChange((value: string) => {
          this.repayRemarkInput = value;
        })

      Button('保存')
        .width('100%')
        .height(46)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(COLOR_PRIMARY)
        .borderRadius(23)
        .margin({ top: 4 })
        .onClick(() => {
          this.saveRepayment();
        })
    }
    .padding(20)
    .width('100%')
  }

  @Builder
  editDebtBuilder() {
    Column({ space: 14 }) {
      Row() {
        Text('修改平台')
          .fontSize(15)
          .fontColor(TEXT_SUB)
        Text('💳 ' + this.editDebtTargetName())
          .fontSize(15)
          .fontColor(TEXT_MAIN)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '70%' })
          .margin({ left: 12 })
      }
      .width('100%')

      Text('欠款金额（元）')
        .fontSize(15)
        .fontColor(TEXT_MAIN)
      TextInput({ placeholder: '修改后的欠款总额', text: this.editDebtAmountInput })
        .type(InputType.NUMBER_DECIMAL)
        .fontSize(15)
        .fontColor(TEXT_MAIN)
        .placeholderFont({ size: 15 })
        .placeholderColor(AppColors.PLACEHOLDER)
        .height(46)
        .backgroundColor('#0D000000')
        .borderRadius(10)
        .id('editDebtInput')
        .onChange((value: string) => {
          this.editDebtAmountInput = value;
        })

      Text('修改后该平台的欠款总额为以上金额，已有还款记录保持不变')
        .fontSize(12)
        .fontColor(TEXT_SUB)
        .width('100%')

      Button(this.savingEditDebt ? '保存中…' : '保存')
        .width('100%')
        .height(46)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(COLOR_PRIMARY)
        .borderRadius(23)
        .margin({ top: 4 })
        .onClick(() => {
          this.saveEditDebt();
        })
    }
    .padding(20)
    .width('100%')
  }

  @Builder
  addPlatformBuilder() {
    Column({ space: 14 }) {
      // 借贷平台（填写金额即添加，可多选）
      if (this.addPlatformCardList.length === 0) {
        Text(this.cardList.length === 0
          ? '暂无借贷平台，可直接新建平台并记录负债'
          : '本月所有平台均已记录负债，可新建平台补充')
          .fontSize(14)
          .fontColor(TEXT_SUB)
          .width('100%')
      } else {
        Text('借贷平台（点选平台后填写金额，可多选）')
          .fontSize(14)
          .fontColor(TEXT_SUB)
          .width('100%')

        ForEach(this.addPlatformCardList, (card: CreditCard) => {
          Column({ space: 10 }) {
            Row() {
              Text('💳 ' + card.name)
                .fontSize(15)
                .fontColor(TEXT_MAIN)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text(this.isCardSelected(card.id) ? '✓' : '')
                .fontSize(13)
                .fontColor('#FFFFFF')
                .textAlign(TextAlign.Center)
                .width(22)
                .height(22)
                .borderRadius(11)
                .border({ width: 1, color: this.isCardSelected(card.id) ? COLOR_PRIMARY : '#33000000' })
                .backgroundColor(this.isCardSelected(card.id) ? COLOR_PRIMARY : Color.Transparent)
            }
            .width('100%')
            .height(48)
            .padding({ left: 14, right: 14 })
            .borderRadius(10)
            .backgroundColor(this.isCardSelected(card.id) ? '#1AFF5A3C' : '#0D000000')
            .onClick(() => {
              this.toggleAddCardSelected(card.id);
            })

            if (this.isCardSelected(card.id)) {
              TextInput({ placeholder: '欠款金额（元）', text: this.addAmountByCard.get(card.id) ?? '' })
                .type(InputType.NUMBER_DECIMAL)
                .fontSize(15)
                .fontColor(TEXT_MAIN)
                .placeholderFont({ size: 14 })
                .placeholderColor(AppColors.PLACEHOLDER)
                .height(44)
                .backgroundColor('#0D000000')
                .borderRadius(10)
                .onChange((value: string) => {
                  this.addAmountByCard.set(card.id, value);
                })
            }
          }
          .width('100%')
        }, (card: CreditCard) => card.id.toString() + '_' + this.addPlatformSession.toString())
      }

      // ＋ 新建平台（连平台和负债一起添加）
      if (!this.showNewPlatformInput) {
        Row() {
          Text('＋ 新建平台')
            .fontSize(14)
            .fontColor(COLOR_PRIMARY)
        }
        .width('100%')
        .height(40)
        .justifyContent(FlexAlign.Center)
        .borderRadius(10)
        .border({ width: 1, color: COLOR_PRIMARY, style: BorderStyle.Dashed })
        .onClick(() => {
          this.showNewPlatformInput = true;
        })
      } else {
        Column({ space: 10 }) {
          Text('新建平台（连负债一起添加）')
            .fontSize(14)
            .fontColor(TEXT_SUB)
            .width('100%')

          TextInput({ placeholder: '平台名称（如：招商银行信用卡）', text: this.newPlatformName })
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .placeholderFont({ size: 15 })
            .placeholderColor(AppColors.PLACEHOLDER)
            .height(46)
            .backgroundColor('#0D000000')
            .borderRadius(10)
            .onChange((value: string) => {
              this.newPlatformName = value;
            })

          Row({ space: 10 }) {
            TextInput({ placeholder: '额度（选填）', text: this.newPlatformLimit })
              .type(InputType.NUMBER_DECIMAL)
              .fontSize(15)
              .fontColor(TEXT_MAIN)
              .placeholderFont({ size: 15 })
              .placeholderColor(AppColors.PLACEHOLDER)
              .height(46)
              .backgroundColor('#0D000000')
              .borderRadius(10)
              .layoutWeight(1)
              .onChange((value: string) => {
                this.newPlatformLimit = value;
              })
            TextInput({ placeholder: '还款日（选填）', text: this.newPlatformDay })
              .type(InputType.NUMBER_DECIMAL)
              .fontSize(15)
              .fontColor(TEXT_MAIN)
              .placeholderFont({ size: 15 })
              .placeholderColor(AppColors.PLACEHOLDER)
              .height(46)
              .backgroundColor('#0D000000')
              .borderRadius(10)
              .layoutWeight(1)
              .onChange((value: string) => {
                this.newPlatformDay = value;
              })
          }
          .width('100%')

          TextInput({ placeholder: '欠款金额（元）', text: this.newPlatformAmount })
            .type(InputType.NUMBER_DECIMAL)
            .fontSize(15)
            .fontColor(TEXT_MAIN)
            .placeholderFont({ size: 15 })
            .placeholderColor(AppColors.PLACEHOLDER)
            .height(46)
            .backgroundColor('#0D000000')
            .borderRadius(10)
            .onChange((value: string) => {
              this.newPlatformAmount = value;
            })

          Row() {
            Text('收起')
              .fontSize(13)
              .fontColor(TEXT_SUB)
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .onClick(() => {
            this.showNewPlatformInput = false;
            this.newPlatformName = '';
            this.newPlatformLimit = '';
            this.newPlatformDay = '';
            this.newPlatformAmount = '';
          })
        }
        .width('100%')
      }

      Button(this.savingAddPlatform ? '保存中…' : '保存')
        .width('100%')
        .height(46)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(COLOR_PRIMARY)
        .borderRadius(23)
        .margin({ top: 4 })
        .onClick(() => {
          this.saveAddPlatformDebt();
        })
    }
    .padding(20)
    .width('100%')
  }

  build() {
    NavDestination() {
      Stack() {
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
            Text(this.billingMonth === '' ? '负债详情' : monthLabel(this.billingMonth))
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT_MAIN)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 10, bottom: 4 })

          Scroll() {
            Column() {
              // 月度汇总卡
              Column({ space: 10 }) {
                Text((this.billingMonth === '' ? '本月' : monthLabel(this.billingMonth)) + '待还')
                  .fontSize(13)
                  .fontColor(TEXT_SUB)
                  .width('100%')
                Text('¥ ' + formatAmount(this.monthRemaining()))
                  .fontSize(30)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COLOR_DEBT)
                Progress({ value: this.monthRepaid(), total: this.monthTotalAmount(), type: ProgressType.Linear })
                  .color(COLOR_REPAID)
                  .backgroundColor('#14000000')
                  .borderRadius(3)
                  .height(6)
                  .width('100%')
                Row() {
                  Text('总欠款 ¥ ' + formatAmount(this.monthTotalAmount()))
                    .fontSize(13)
                    .fontColor(TEXT_SUB)
                  Blank()
                  Text('已还款 ¥ ' + formatAmount(this.monthRepaid()))
                    .fontSize(13)
                    .fontColor(TEXT_SUB)
                  Blank()
                  Text('进度 ' + formatPercent(this.monthRepaid(), this.monthTotalAmount()) + '%')
                    .fontSize(13)
                    .fontColor(COLOR_REMAIN)
                }
                .width('100%')

                Text('利息支出 ¥ ' + formatAmount(this.monthFee))
                  .fontSize(13)
                  .fontColor(COLOR_REMAIN)
                  .width('100%')
              }
              .width('100%')
              .padding({ left: 18, right: 18, top: 14, bottom: 18 })
              .borderRadius(16)
              .backgroundColor(CARD_BG)
              .margin({ left: 12, right: 12, top: 6 })

              // 平台负债标题
              Row() {
                Text('平台负债')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT_MAIN)
                Blank()
                Text(`共 ${this.monthDebts.length} 个`)
                  .fontSize(12)
                  .fontColor(TEXT_SUB)
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 14, bottom: 8 })

                // 所有平台负债卡：平铺展示，点击卡片展开该平台还款记录
                if (this.monthDebts.length > 0) {
                Column({ space: 10 }) {
                  ForEach(this.monthDebts, (d: DebtItem) => {
                    Column() {
                      // 卡头：平台名 + 剩余 + 展开指示
                      Row() {
                        Text('💳 ' + this.debtPlatformName(d))
                          .fontSize(15)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(TEXT_MAIN)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .constraintSize({ maxWidth: '48%' })
                        Blank()
                        Text('剩余 ¥ ' + formatAmount(d.getRemaining()))
                          .fontSize(14)
                          .fontWeight(FontWeight.Bold)
                          .fontColor(d.getRemaining() > 0 ? COLOR_REMAIN : COLOR_REPAID)
                        Text(this.selectedDebtId === d.id ? ' ▲' : ' ▼')
                          .fontSize(12)
                          .fontColor(TEXT_SUB)
                      }
                      .width('100%')
                      .onClick(() => {
                        this.toggleDebt(d.id);
                      })

                      // 还款进度
                      Progress({
                        value: d.repaidAmount,
                        total: d.totalAmount,
                        type: ProgressType.Linear
                      })
                        .color(COLOR_REPAID)
                        .backgroundColor('#14000000')
                        .borderRadius(3)
                        .height(5)
                        .width('100%')
                        .margin({ top: 10 })

                      Text('欠款 ¥ ' + formatAmount(d.totalAmount) + ' · 已还 ¥ ' + formatAmount(d.repaidAmount))
                        .fontSize(12)
                        .fontColor(TEXT_SUB)
                        .width('100%')
                        .margin({ top: 6 })

                      // 展开态：该平台还款记录 + 操作按钮
                      if (this.selectedDebtId === d.id) {
                        Row() {
                          Text('还款记录')
                            .fontSize(13)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(TEXT_SUB)
                          Blank()
                          Text(`共 ${this.repayList.length} 条`)
                            .fontSize(11)
                            .fontColor(TEXT_SUB)
                        }
                        .width('100%')
                        .margin({ top: 12, bottom: 6 })

                        if (this.repayList.length === 0) {
                          Text('该平台暂无还款记录')
                            .fontSize(12)
                            .fontColor(TEXT_SUB)
                            .width('100%')
                        } else {
                          Column({ space: 8 }) {
                            ForEach(this.repayList, (item: RepaymentItem) => {
                              Row({ space: 10 }) {
                                Column({ space: 4 }) {
                                  Text(repayChannelName(item.channel))
                                    .fontSize(14)
                                    .fontWeight(FontWeight.Medium)
                                    .fontColor(item.channel === RepayChannel.POS_MACHINE ? COLOR_REMAIN : TEXT_MAIN)
                                  Text(item.repayDate + (item.remark === '' ? '' : ' · ' + item.remark))
                                    .fontSize(12)
                                    .fontColor(TEXT_SUB)
                                    .maxLines(1)
                                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                                }
                                .alignItems(HorizontalAlign.Start)
                                .layoutWeight(1)

                                Column({ space: 3 }) {
                                  if (item.channel === RepayChannel.POS_MACHINE) {
                                    Text('到账 ¥ ' + formatAmount(item.creditedAmount))
                                      .fontSize(14)
                                      .fontWeight(FontWeight.Bold)
                                      .fontColor(COLOR_REPAID)
                                    if (item.fee > 0) {
                                      Text('刷卡 ¥ ' + formatAmount(item.creditedAmount + item.fee))
                                        .fontSize(12)
                                        .fontColor(TEXT_MAIN)
                                      Text('利息支出 ¥ ' + formatAmount(item.fee))
                                        .fontSize(11)
                                        .fontColor(TEXT_SUB)
                                    }
                                  } else {
                                    Text('+¥ ' + formatAmount(item.amount))
                                      .fontSize(14)
                                      .fontWeight(FontWeight.Bold)
                                      .fontColor(COLOR_REPAID)
                                    if (item.fee > 0) {
                                      Text('手续费 ¥ ' + formatAmount(item.fee))
                                        .fontSize(11)
                                        .fontColor(TEXT_SUB)
                                    }
                                  }
                                }
                                .alignItems(HorizontalAlign.End)
                              }
                              .width('100%')
                              .padding(12)
                              .borderRadius(12)
                              .backgroundColor('#F7F8FA')
                              .gesture(LongPressGesture().onAction(() => {
                                this.confirmDeleteRepayment(item);
                              }))
                            }, (item: RepaymentItem) => item.id.toString())
                          }
                          .width('100%')
                        }

                        // 操作按钮
                        Row({ space: 10 }) {
                          Button('✎ 修改欠款')
                            .fontSize(14)
                            .fontColor(COLOR_PRIMARY)
                            .backgroundColor('#1AFF5A3C')
                            .borderRadius(20)
                            .height(40)
                            .layoutWeight(1)
                            .onClick(() => {
                              this.openEditDebtSheet(d.id);
                            })
                          Button('还款')
                            .fontSize(14)
                            .fontColor('#FFFFFF')
                            .backgroundColor(COLOR_PRIMARY)
                            .borderRadius(20)
                            .height(40)
                            .layoutWeight(1)
                            .onClick(() => {
                              this.openRepaySheet(d.id);
                            })
                        }
                        .width('100%')
                        .margin({ top: 12 })
                      }
                    }
                    .padding(16)
                    .borderRadius(16)
                    .backgroundColor(CARD_BG)
                    .gesture(LongPressGesture().onAction(() => {
                      this.confirmDeleteDebt(d);
                    }))
                  }, (d: DebtItem) => d.id.toString())
                }
                .width('100%')

                // ＋ 添加一条负债（整行虚线入口，与首页弹窗一致）
                Row() {
                  Text('＋ 添加一条负债')
                    .fontSize(14)
                    .fontColor(COLOR_PRIMARY)
                }
                .width('100%')
                .height(40)
                .justifyContent(FlexAlign.Center)
                .borderRadius(10)
                .border({ width: 1, color: COLOR_PRIMARY, style: BorderStyle.Dashed })
                .margin({ left: 12, right: 12, top: 10 })
                .onClick(() => {
                  this.openAddPlatformSheet();
                })
              } else {
                // 该月暂无负债：空态引导添加
                Column({ space: 14 }) {
                  Text('本月暂无负债记录')
                    .fontSize(15)
                    .fontColor(TEXT_SUB)
                  Button('＋ 添加负债')
                    .fontSize(15)
                    .fontColor('#FFFFFF')
                    .backgroundColor(COLOR_PRIMARY)
                    .borderRadius(22)
                    .height(44)
                    .width('62%')
                    .onClick(() => {
                      this.openAddPlatformSheet();
                    })
                  // 有历史数据时才显示“复制月份”入口
                  if (this.monthsWithData.length > 0) {
                    Button('复制历史月份负债')
                      .fontSize(14)
                      .fontColor(COLOR_PRIMARY)
                      .backgroundColor('#1AFF5A3C')
                      .borderRadius(20)
                      .height(40)
                      .width('54%')
                      .onClick(() => {
                        this.copyFromMonthPicker();
                      })
                  }
                }
                .width('100%')
                .padding({ top: 28, bottom: 28 })
                .alignItems(HorizontalAlign.Center)
              }
            }
            .width('100%')
            .constraintSize({ minHeight: '100%' })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)

          // 底部记一笔还款
          Row() {
            Button('＋ 记一笔还款')
              .width('92%')
              .height(48)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .backgroundColor(COLOR_PRIMARY)
              .borderRadius(24)
              .onClick(() => {
                if (this.selectedDebtId < 0) {
                  this.showToast('请先点击平台卡片展开，再记还款');
                  return;
                }
                this.openRepaySheet(this.selectedDebtId);
              })
          }
          .width('100%')
          .padding({ top: 8, bottom: 14 })
          .justifyContent(FlexAlign.Center)
        }
        .height('100%')
        .width('100%')
        .backgroundColor(PAGE_BG)

        // ─── 自定义半模态叠加层（替代 bindSheet，解决 Navigation Stack 兼容性问题） ───

        // 记一笔还款
        Column() {
          Column() {}
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#60000000')
            .onClick(() => { this.showRepaySheet = false; })
          Column() {
            Row() {
              Column() {}.width(40).height(4).borderRadius(2).backgroundColor('#E0E0E0')
            }
            .width('100%').justifyContent(FlexAlign.Center).padding({ top: 8, bottom: 4 })
            Row() {
              Text('记一笔还款').fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
              Blank()
              Text('✕').fontSize(18).fontColor(TEXT_SUB).onClick(() => { this.showRepaySheet = false; })
            }
            .width('100%').padding({ left: 16, right: 16, bottom: 8 })
            Scroll() {
              this.addRepayBuilder()
            }
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
          .width('100%').height('75%').backgroundColor(CARD_BG).borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%').height('100%').backgroundColor('#60000000')
        .visibility(this.showRepaySheet ? Visibility.Visible : Visibility.None)

        // 修改欠款
        Column() {
          Column() {}
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#60000000')
            .onClick(() => { this.showEditDebtSheet = false; })
          Column() {
            Row() {
              Column() {}.width(40).height(4).borderRadius(2).backgroundColor('#E0E0E0')
            }
            .width('100%').justifyContent(FlexAlign.Center).padding({ top: 8, bottom: 4 })
            Row() {
              Text('修改欠款').fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
              Blank()
              Text('✕').fontSize(18).fontColor(TEXT_SUB).onClick(() => { this.showEditDebtSheet = false; })
            }
            .width('100%').padding({ left: 16, right: 16, bottom: 8 })
            Scroll() {
              this.editDebtBuilder()
            }
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
          .width('100%').height('55%').backgroundColor(CARD_BG).borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%').height('100%').backgroundColor('#60000000')
        .visibility(this.showEditDebtSheet ? Visibility.Visible : Visibility.None)

        // 选择要还款的平台
        Column() {
          Column() {}
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#60000000')
            .onClick(() => { this.showRepayCardSheet = false; })
          Column() {
            Row() {
              Column() {}.width(40).height(4).borderRadius(2).backgroundColor('#E0E0E0')
            }
            .width('100%').justifyContent(FlexAlign.Center).padding({ top: 8, bottom: 4 })
            Scroll() {
              this.repayCardPicker()
            }
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
          .width('100%').height('50%').backgroundColor(CARD_BG).borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%').height('100%').backgroundColor('#60000000')
        .visibility(this.showRepayCardSheet ? Visibility.Visible : Visibility.None)

        // 添加平台负债
        Column() {
          Column() {}
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#60000000')
            .onClick(() => { this.showAddPlatformSheet = false; })
          Column() {
            Row() {
              Column() {}.width(40).height(4).borderRadius(2).backgroundColor('#E0E0E0')
            }
            .width('100%').justifyContent(FlexAlign.Center).padding({ top: 8, bottom: 4 })
            Row() {
              Text('添加负债').fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_MAIN)
              Blank()
              Text('✕').fontSize(18).fontColor(TEXT_SUB).onClick(() => { this.showAddPlatformSheet = false; })
            }
            .width('100%').padding({ left: 16, right: 16, bottom: 8 })
            Scroll() {
              this.addPlatformBuilder()
            }
            .layoutWeight(1)
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          }
          .width('100%').height('75%').backgroundColor(CARD_BG).borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%').height('100%').backgroundColor('#60000000')
        .visibility(this.showAddPlatformSheet ? Visibility.Visible : Visibility.None)
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .onShown(() => {
      if (this.hasShownOnce) {
        this.refreshAll();
      }
      this.hasShownOnce = true;
    })
    .onReady((ctx: NavDestinationContext) => {
      this.pathStack = ctx.pathStack;
      if (typeof ctx.pathInfo.param === 'string') {
        // 按月份直接打开（该月可能还没有负债记录），进入后可添加负债
        this.billingMonth = ctx.pathInfo.param as string;
        this.refreshAll();
        return;
      }
      this.debtId = ctx.pathInfo.param as number;
      this.db.getDebt(this.debtId)
        .then((debt: DebtItem | null) => {
          if (debt === null) {
            this.showToast('负债不存在');
            this.pathStack.pop(true);
            return;
          }
          this.billingMonth = debt.billingMonth;
          this.selectedDebtId = debt.id;
          this.repayTargetDebtId = debt.id;
          this.refreshAll();
        })
        .catch((error: BusinessError) => {
          this.showToast(ErrorHandler.handle(error, '数据加载失败'));
        });
    })
  }
}
