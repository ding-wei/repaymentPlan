import { AppColors } from './Colors';

/** 公共 UI 构建器，减少各页面重复代码 */

/** 统计卡片：标题 + 金额 + 颜色 */
@Builder
export function StatCard(title: string, value: string, color: string, fontSize: number = 34) {
  Column({ space: 10 }) {
    Text(title)
      .fontSize(13)
      .fontColor(AppColors.TEXT_SUB)
    Text(value)
      .fontSize(fontSize)
      .fontWeight(FontWeight.Bold)
      .fontColor(color)
  }
  .width('100%')
  .padding({ left: 20, right: 20, top: 20, bottom: 20 })
  .backgroundColor(AppColors.CARD_BG)
  .borderRadius(16)
}

/** 主按钮：统一样式 */
@Builder
export function PrimaryButton(text: string, onClick: () => void, width: string = '100%') {
  Button(text)
    .width(width)
    .height(48)
    .fontSize(16)
    .fontWeight(FontWeight.Medium)
    .fontColor('#FFFFFF')
    .backgroundColor(AppColors.COLOR_PRIMARY)
    .borderRadius(24)
    .onClick(onClick)
}

/** 表单输入框：统一样式 */
@Builder
export function FormInput(placeholder: string, text: string, onChange: (value: string) => void,
  inputType?: InputType) {
  TextInput({ placeholder: placeholder, text: text })
    .fontSize(15)
    .fontColor(AppColors.TEXT_MAIN)
    .placeholderFont({ size: 15 })
    .height(46)
    .backgroundColor(AppColors.ITEM_BG)
    .borderRadius(10)
    .padding({ left: 12, right: 12 })
    .onChange(onChange)
}

/** 拖拽指示条 */
@Builder
export function DragIndicator() {
  Row()
    .width(40)
    .height(4)
    .borderRadius(2)
    .backgroundColor(AppColors.INDICATOR_BG)
}

/** 半模态遮罩层 */
@Builder
export function SheetOverlay(onClick: () => void) {
  Column()
    .width('100%')
    .height('100%')
    .backgroundColor(AppColors.OVERLAY_BG)
    .onClick(onClick)
}

/** 弹窗头部：标题 + 关闭按钮 */
@Builder
export function SheetHeader(title: string, onClose: () => void) {
  Row() {
    Text(title)
      .fontSize(18)
      .fontWeight(FontWeight.Bold)
      .fontColor(AppColors.TEXT_MAIN)
    Blank()
    Text('✕')
      .fontSize(20)
      .fontColor(AppColors.TEXT_SUB)
      .onClick(onClose)
  }
  .width('100%')
  .padding({ left: 20, right: 20, bottom: 8 })
}
