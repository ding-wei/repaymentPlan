import { CreditCard, formatAmount } from '../model/DebtModels';
import { DebtDb } from '../database/DebtDb';
import { BusinessError } from '@kit.BasicServicesKit';
import { AppColors } from '../common/Colors';
import { ErrorHandler } from '../common/ErrorHandler';
import { Validators } from '../common/Validators';

const PAGE_BG: string = AppColors.PAGE_BG;
const CARD_BG: string = AppColors.CARD_BG;
const TEXT_MAIN: string = AppColors.TEXT_MAIN;
const TEXT_SUB: string = AppColors.TEXT_SUB;
const COLOR_PRIMARY: string = AppColors.COLOR_PRIMARY;
const COLOR_LIMIT: string = AppColors.COLOR_LIMIT;

@Component
export struct CreditCardPage {
  @Consume('navPathStack') pathStack: NavPathStack;
  @State cardList: CreditCard[] = [];
  @State showForm: boolean = false;
  @State editId: number | null = null;
  @State nameInput: string = '';
  @State limitInput: string = '';
  @State dayInput: string = '';
  private db: DebtDb = DebtDb.getInstance();
  private fromRepayFlow: boolean = false;

  aboutToAppear(): void {
    // 从"记一笔还款"流程跳转而来：自动弹出添加表单
    this.fromRepayFlow = AppStorage.get<boolean>('cc_auto_add') === true;
    if (this.fromRepayFlow) {
      AppStorage.setOrCreate('cc_auto_add', false);
      this.openAdd();
    }
    this.loadCards();
  }

  private loadCards(): void {
    this.db.listCreditCards()
      .then((list: CreditCard[]) => {
        this.cardList = list;
      })
      .catch((_e: BusinessError) => {
        ErrorHandler.log(_e, 'loadCards');
      });
  }

  private openAdd(): void {
    this.editId = null;
    this.nameInput = '';
    this.limitInput = '';
    this.dayInput = '';
    this.showForm = true;
  }

  private openEdit(card: CreditCard): void {
    this.editId = card.id;
    this.nameInput = card.name;
    this.limitInput = card.creditLimit.toString();
    this.dayInput = card.repaymentDay.toString();
    this.showForm = true;
  }

  private saveCard(): void {
    const name = this.nameInput.trim();
    if (!Validators.isNonEmpty(name)) {
      this.showToast('请输入借贷平台名称');
      return;
    }
    const limit = Number.parseFloat(this.limitInput);
    if (Number.isNaN(limit) || limit <= 0) {
      this.showToast('请输入有效的信用额度');
      return;
    }
    if (!Validators.isValidAmount(limit)) {
      this.showToast('信用额度超出限制');
      return;
    }
    const day = Number.parseInt(this.dayInput);
    if (!Validators.isValidDay(day)) {
      this.showToast('还款日应在1-31之间');
      return;
    }
    if (this.editId !== null) {
      this.db.updateCreditCard(this.editId, name, limit, day)
        .then(() => {
          this.showForm = false;
          this.loadCards();
        })
        .catch((_e: BusinessError) => { ErrorHandler.log(_e, 'updateCreditCard'); });
    } else {
      this.db.insertCreditCard(name, limit, day)
        .then(() => {
          this.showForm = false;
          this.loadCards();
          if (this.fromRepayFlow) {
            this.fromRepayFlow = false;
            this.pathStack.pop(true);
          }
        })
        .catch((_e: BusinessError) => { ErrorHandler.log(_e, 'insertCreditCard'); });
    }
  }

  private deleteCard(id: number): void {
    this.db.deleteCreditCard(id)
      .then(() => {
        this.loadCards();
      })
      .catch((_e: BusinessError) => { ErrorHandler.log(_e, 'deleteCreditCard'); });
  }

  private async confirmDeleteCard(card: CreditCard): Promise<void> {
    const count = await this.db.countDebtsByCard(card.id);
    if (count < 0) {
      this.showToast('查询负债记录失败，请重试');
      return;
    }
    if (count > 0) {
      AlertDialog.show({
        title: '无法删除',
        message: `「${card.name}」还有 ${count} 笔负债记录，请先在对应月份删除负债后再删除平台`,
        confirm: {
          value: '知道了',
          action: () => {
          }
        }
      });
      return;
    }
    AlertDialog.show({
      title: '删除借贷平台',
      message: `确定删除「${card.name}」吗？`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#D93025',
        action: () => {
          this.deleteCard(card.id);
        }
      }
    });
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  // 点击表单空白区域收起软键盘（faqs-arkui-296）
  private hideKeyboard(): void {
    this.getUIContext().getFocusController().clearFocus();
  }

  build() {
    Stack() {
      Column() {
        // 标题栏
        Row() {
          Text('←')
            .fontSize(20)
            .fontColor(TEXT_MAIN)
            .padding({ right: 8 })
            .onClick(() => {
              this.pathStack.pop(true);
            })
          Text('借贷平台管理')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_MAIN)
          Blank()
          Button({ type: ButtonType.Normal, stateEffect: true }) {
            Text('＋ 添加')
              .fontSize(15)
              .fontColor(COLOR_PRIMARY)
              .fontWeight(FontWeight.Medium)
          }
          .backgroundColor('transparent')
          .onClick(() => {
            this.openAdd();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 8 })

        if (this.cardList.length === 0) {
          Column() {
            Text('暂无信用卡')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(TEXT_SUB)
              .margin({ top: 60 })
            Text('点击右上角「＋ 添加」添加信用卡')
              .fontSize(14)
              .fontColor(TEXT_SUB)
              .margin({ top: 8 })
          }
          .width('100%')
        } else {
          List() {
            ForEach(this.cardList, (card: CreditCard) => {
              ListItem() {
                Column() {
                  Row() {
                    Text(card.name)
                      .fontSize(17)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(TEXT_MAIN)
                    Blank()
                    Text('还款日 ' + card.repaymentDay + '号')
                      .fontSize(13)
                      .fontColor(TEXT_SUB)
                  }
                  .width('100%')

                  Row({ space: 4 }) {
                    Text('额度 ¥ ' + formatAmount(card.creditLimit))
                      .fontSize(15)
                      .fontColor(COLOR_LIMIT)
                      .fontWeight(FontWeight.Medium)
                  }
                  .width('100%')
                  .margin({ top: 4 })

                  Row() {
                    Blank()
                    Text('编辑')
                      .fontSize(13)
                      .fontColor(COLOR_PRIMARY)
                      .onClick(() => {
                        this.openEdit(card);
                      })
                    Text('删除')
                      .fontSize(13)
                      .fontColor('#D93025')
                      .margin({ left: 16 })
                      .onClick(() => {
                        this.confirmDeleteCard(card);
                      })
                  }
                  .width('100%')
                  .margin({ top: 8 })
                }
                .padding(14)
                .width('100%')
                .backgroundColor(CARD_BG)
                .borderRadius(12)
              }
            })
          }
          .width('100%')
          .padding({ left: 12, right: 12 })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(PAGE_BG)

      // ─── 自定义表单叠加层（替代 bindSheet，解决 Navigation 兼容性问题） ───
      if (this.showForm) {
        Stack({ alignContent: Alignment.Bottom }) {
          // 遮罩
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#60000000')
            .onClick(() => {
              this.showForm = false;
            })

          // 表单面板
          Column() {
            Row()
              .width(36)
              .height(4)
              .borderRadius(2)
              .backgroundColor('#E0E0E0')
              .margin({ top: 12, bottom: 4 })

            Row() {
              Text(this.editId !== null ? '编辑借贷平台' : '添加借贷平台')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(TEXT_MAIN)
              Blank()
              Text('✕')
                .fontSize(20)
                .fontColor(TEXT_SUB)
                .onClick(() => {
                  this.showForm = false;
                })
            }
            .width('100%')
            .padding({ left: 20, right: 20, bottom: 8 })

            Column({ space: 14 }) {
              Column({ space: 6 }) {
                Text('借贷平台名称')
                  .fontSize(13)
                  .fontColor(TEXT_SUB)
                  .width('100%')
                TextInput({ placeholder: '如 招商银行', text: this.nameInput })
                  .fontSize(15)
                  .fontColor(TEXT_MAIN)
                  .placeholderFont({ size: 15 })
                  .placeholderColor(AppColors.PLACEHOLDER)
                  .height(46)
                  .backgroundColor('#F5F5F5')
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .onChange((v: string) => {
                    this.nameInput = v;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('额度')
                  .fontSize(13)
                  .fontColor(TEXT_SUB)
                  .width('100%')
                TextInput({ placeholder: '请输入额度', text: this.limitInput })
                  .fontSize(15)
                  .fontColor(TEXT_MAIN)
                  .placeholderFont({ size: 15 })
                  .placeholderColor(AppColors.PLACEHOLDER)
                  .height(46)
                  .backgroundColor('#F5F5F5')
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .type(InputType.Number)
                  .onChange((v: string) => {
                    this.limitInput = v;
                  })
              }
              .width('100%')

              Column({ space: 6 }) {
                Text('还款日')
                  .fontSize(13)
                  .fontColor(TEXT_SUB)
                  .width('100%')
                TextInput({ placeholder: '请输入还款日（1-31）', text: this.dayInput })
                  .fontSize(15)
                  .fontColor(TEXT_MAIN)
                  .placeholderFont({ size: 15 })
                  .placeholderColor(AppColors.PLACEHOLDER)
                  .height(46)
                  .backgroundColor('#F5F5F5')
                  .borderRadius(10)
                  .padding({ left: 12, right: 12 })
                  .type(InputType.Number)
                  .onChange((v: string) => {
                    this.dayInput = v;
                  })
              }
              .width('100%')

              Button('保存')
                .width('100%')
                .height(46)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .backgroundColor(COLOR_PRIMARY)
                .borderRadius(23)
                .onClick(() => {
                  this.saveCard();
                })
            }
            .padding(20)
            .width('100%')
          }
          .width('100%')
          .backgroundColor('#FFFFFF')
          .borderRadius({ topLeft: 20, topRight: 20 })
          .shadow({ radius: 20, color: '#1A000000', offsetX: 0, offsetY: -4 })
          .onClick(() => {
            // 点击面板空白处（标题/标签等非输入区域）收起键盘
            this.hideKeyboard();
          })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
